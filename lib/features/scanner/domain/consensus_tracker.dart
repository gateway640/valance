import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/scoring/omr_thresholds.dart';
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

/// Enforces 3-consecutive-frame agreement and suppresses duplicate scans of the
/// same sheet until a different sheet appears.
class ConsensusTracker {
  ConsensusTracker({this.thresholds = const OmrThresholds()});

  final OmrThresholds thresholds;
  final List<OmrFrameResult> _buffer = [];
  String? _activeKey;
  String? _lastAcceptedKey;

  String? get lastAcceptedKey => _lastAcceptedKey;
  int get currentBufferCount => _buffer.length;

  /// Clears active frame buffer without clearing the last accepted sheet lock.
  void clearBuffer() {
    _buffer.clear();
    _activeKey = null;
  }

  /// Clears the duplicate sheet lock so the previous sheet can be scanned again
  /// (for example after Undo or Replace).
  void clearLock() {
    _lastAcceptedKey = null;
    clearBuffer();
  }

  /// Records one valid warped [frame] (with non-null [OmrFrameResult.codePayload]).
  ConsensusDecision addFrame(OmrFrameResult frame) {
    final payload = frame.codePayload;
    if (payload == null) {
      return ConsensusDecision(
        state: ConsensusState.collecting,
        framesCollected: 0,
        requiredFrames: thresholds.consensusFrames,
      );
    }

    final key = payload.encode();
    if (_lastAcceptedKey == key) {
      return ConsensusDecision(
        state: ConsensusState.ignoredAlreadyScanned,
        framesCollected: 0,
        requiredFrames: thresholds.consensusFrames,
        sheetKey: key,
      );
    }

    if (_activeKey != key) {
      _activeKey = key;
      _buffer.clear();
    }

    _buffer.add(frame);
    if (_buffer.length < thresholds.consensusFrames) {
      return ConsensusDecision(
        state: ConsensusState.collecting,
        framesCollected: _buffer.length,
        requiredFrames: thresholds.consensusFrames,
        sheetKey: key,
      );
    }

    // Merge the last N consecutive frames.
    final frames = _buffer.sublist(_buffer.length - thresholds.consensusFrames);
    final merged = _mergeFrames(frames);
    _lastAcceptedKey = key;
    _buffer.clear();
    _activeKey = null;

    return ConsensusDecision(
      state: merged.disagreedQuestions.isEmpty && !merged.setDisagreed
          ? ConsensusState.accepted
          : ConsensusState.acceptedWithDisagreementFlags,
      framesCollected: thresholds.consensusFrames,
      requiredFrames: thresholds.consensusFrames,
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
      final avgScores = List<double>.filled(optCount, 0.0);

      for (final f in frames) {
        final q = f.questions[qi];
        for (var oi = 0; oi < optCount; oi++) {
          avgScores[oi] += q.fillScores[oi] / frames.length;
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
            fillScores: List.unmodifiable(avgScores),
            detectedOptions: firstOpts,
            status: firstQ.status,
            flag: firstQ.flag,
          ),
        );
      } else {
        disagreedQuestions.add(firstQ.questionNumber);
        mergedQuestions.add(
          QuestionClassification(
            questionNumber: firstQ.questionNumber,
            fillScores: List.unmodifiable(avgScores),
            detectedOptions: base.questions[qi].detectedOptions,
            status: QuestionReadStatus.doubtful,
            flag: AnswerFlag.doubtful,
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
      if (setDisagreed) {
        mergedSet = SetClassification(
          setIndex: null,
          status: SetReadStatus.doubtful,
          fillScores: avgSetScores,
        );
      } else {
        mergedSet = SetClassification(
          setIndex: firstSet.setIndex,
          status: firstSet.status,
          fillScores: avgSetScores,
        );
      }
    }

    final merged = OmrFrameResult(
      status: base.status,
      instruction: base.instruction,
      detectedMarkers: base.detectedMarkers,
      blurVariance: base.blurVariance,
      glareRatio: base.glareRatio,
      sheetAreaRatio: base.sheetAreaRatio,
      processingMs: base.processingMs,
      codePayload: base.codePayload,
      rawBarcodeText: base.rawBarcodeText,
      setClassification: mergedSet,
      questions: mergedQuestions,
      warpedGrayBytes: base.warpedGrayBytes,
      warpedPngBytes: base.warpedPngBytes,
    );

    return (
      result: merged,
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
