import '../../../core/scoring/bubble_classifier.dart';
import '../../../omr/score/decide.dart';
import 'scan_pipeline_models.dart';

enum ConsensusState {
  collecting,
  ignoredAlreadyScanned,
  accepted,
  acceptedWithDisagreementFlags,
}

class ConsensusDecision {
  const ConsensusDecision({
    required this.state,
    required this.framesCollected,
    required this.requiredFrames,
    this.sheetKey,
    this.mergedResult,
    this.disagreedQuestions = const {},
    this.setDisagreed = false,
  });

  final ConsensusState state;
  final int framesCollected;
  final int requiredFrames;
  final String? sheetKey;
  final OmrFrameResult? mergedResult;
  final Set<int> disagreedQuestions;
  final bool setDisagreed;
}

/// Optional multi-frame agreement tracker over [OmrFrameResult] coverages.
class ConsensusTracker {
  ConsensusTracker({this.requiredFrames = 3});

  final int requiredFrames;
  final List<OmrFrameResult> _buffer = [];
  String? _activeKey;
  String? _lastAcceptedKey;

  String? get lastAcceptedKey => _lastAcceptedKey;
  int get currentBufferCount => _buffer.length;

  void clearBuffer() {
    _buffer.clear();
    _activeKey = null;
  }

  void clearLock() {
    _lastAcceptedKey = null;
    clearBuffer();
  }

  ConsensusDecision addFrame(OmrFrameResult frame) {
    final payload = frame.codePayload;
    if (payload == null) {
      return ConsensusDecision(
        state: ConsensusState.collecting,
        framesCollected: 0,
        requiredFrames: requiredFrames,
      );
    }

    final key = payload.encode();
    if (_lastAcceptedKey == key) {
      return ConsensusDecision(
        state: ConsensusState.ignoredAlreadyScanned,
        framesCollected: 0,
        requiredFrames: requiredFrames,
        sheetKey: key,
      );
    }

    if (_activeKey != key) {
      _activeKey = key;
      _buffer.clear();
    }

    _buffer.add(frame);
    if (_buffer.length < requiredFrames) {
      return ConsensusDecision(
        state: ConsensusState.collecting,
        framesCollected: _buffer.length,
        requiredFrames: requiredFrames,
        sheetKey: key,
      );
    }

    final frames = _buffer.sublist(_buffer.length - requiredFrames);
    final merged = _mergeFrames(frames);
    _lastAcceptedKey = key;
    _buffer.clear();
    _activeKey = null;

    return ConsensusDecision(
      state: merged.disagreedQuestions.isEmpty && !merged.setDisagreed
          ? ConsensusState.accepted
          : ConsensusState.acceptedWithDisagreementFlags,
      framesCollected: requiredFrames,
      requiredFrames: requiredFrames,
      sheetKey: key,
      mergedResult: merged.result,
      disagreedQuestions: merged.disagreedQuestions,
      setDisagreed: merged.setDisagreed,
    );
  }

  ({
    OmrFrameResult result,
    Set<int> disagreedQuestions,
    bool setDisagreed,
  }) _mergeFrames(List<OmrFrameResult> frames) {
    final base = frames.last;
    final qCount = base.questions.length;
    final disagreedQuestions = <int>{};
    final mergedQuestions = <QuestionClassification>[];

    for (var qi = 0; qi < qCount; qi++) {
      final firstQ = frames.first.questions[qi];
      final optCount = firstQ.fillScores.length;

      final avgCov = List<double>.filled(optCount, 0.0);
      for (final f in frames) {
        final q = f.questions[qi];
        for (var oi = 0; oi < optCount && oi < q.fillScores.length; oi++) {
          avgCov[oi] += q.fillScores[oi] / frames.length;
        }
      }

      final firstOpts = firstQ.detectedOptions;
      final firstFlag = firstQ.flag;
      var allAgree = true;
      for (var fi = 1; fi < frames.length; fi++) {
        final otherQ = frames[fi].questions[qi];
        if (otherQ.flag != firstFlag ||
            !_listEquals(otherQ.detectedOptions, firstOpts)) {
          allAgree = false;
          break;
        }
      }

      if (allAgree) {
        mergedQuestions.add(
          QuestionClassification(
            questionNumber: firstQ.questionNumber,
            fillScores: List.unmodifiable(avgCov),
            detectedOptions: firstOpts,
            status: firstQ.status,
            flag: firstQ.flag,
            omrStatus: firstQ.omrStatus,
            confidence: firstQ.confidence,
          ),
        );
      } else {
        disagreedQuestions.add(firstQ.questionNumber);
        mergedQuestions.add(
          QuestionClassification(
            questionNumber: firstQ.questionNumber,
            fillScores: List.unmodifiable(avgCov),
            detectedOptions: base.questions[qi].detectedOptions,
            status: QuestionReadStatus.doubtful,
            flag: AnswerFlag.doubtful,
            omrStatus: Status.ambiguous,
            confidence: 0.0,
          ),
        );
      }
    }

    var setDisagreed = false;
    SetClassification? mergedSet = base.setClassification;
    if (mergedSet != null &&
        mergedSet.status != SetReadStatus.notApplicable) {
      final firstSet = frames.first.setClassification!;
      final avgSetScores =
          List<double>.filled(firstSet.fillScores.length, 0.0);
      for (final f in frames) {
        final s = f.setClassification!;
        for (var i = 0; i < avgSetScores.length; i++) {
          avgSetScores[i] += s.fillScores[i] / frames.length;
        }
      }
      for (var fi = 1; fi < frames.length; fi++) {
        final other = frames[fi].setClassification!;
        if (other.status != firstSet.status ||
            other.setIndex != firstSet.setIndex) {
          setDisagreed = true;
          break;
        }
      }
      mergedSet = SetClassification(
        setIndex: setDisagreed ? null : firstSet.setIndex,
        status: setDisagreed ? SetReadStatus.doubtful : firstSet.status,
        fillScores: avgSetScores,
      );
    }

    return (
      result: OmrFrameResult(
        status: base.status,
        instruction: base.instruction,
        detectedMarkers: base.detectedMarkers,
        detectedQuadNormalized: base.detectedQuadNormalized,
        blurVariance: base.blurVariance,
        glareRatio: base.glareRatio,
        sheetAreaRatio: base.sheetAreaRatio,
        sourceBubblePx: base.sourceBubblePx,
        maxRuleLineOffsetPx: base.maxRuleLineOffsetPx,
        sheetQuality: base.sheetQuality,
        mu0: base.mu0,
        mu1: base.mu1,
        emptyThreshold: base.emptyThreshold,
        filledThreshold: base.filledThreshold,
        rotated180: base.rotated180,
        warpedWidth: base.warpedWidth,
        warpedHeight: base.warpedHeight,
        processingMs: base.processingMs,
        codePayload: base.codePayload,
        rawBarcodeText: base.rawBarcodeText,
        setClassification: mergedSet,
        questions: mergedQuestions,
        warpedGrayBytes: base.warpedGrayBytes,
        warpedPngBytes: base.warpedPngBytes,
        alignedOverlayPngBytes: base.alignedOverlayPngBytes,
      ),
      disagreedQuestions: disagreedQuestions,
      setDisagreed: setDisagreed,
    );
  }

  static bool _listEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
