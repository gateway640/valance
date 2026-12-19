import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vibration/vibration.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/scoring/exam_scorer.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../omr/live_capture_tracker.dart'
    show LiveCaptureStabilityTracker, LivePreviewDetection;
import '../../../omr/template/sheet_template.dart' show Point2D, SheetTemplate;
import '../../exams/presentation/exams_controller.dart';
import '../../results/presentation/widgets/sheet_answer_overlay_view.dart';
import '../domain/omr_frame_processor.dart';
import '../domain/scan_pipeline_models.dart';
import 'scanner_controller.dart';

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({
    super.key,
    required this.examId,
    this.pickGalleryImagesOverride,
  });

  final int examId;

  /// Optional test hook overriding gallery multi-image picking so end-to-end
  /// widget tests can feed real OMR image bytes without platform dialogs.
  @visibleForTesting
  final Future<List<Uint8List>> Function()? pickGalleryImagesOverride;

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _CapturedSheetReview {
  const _CapturedSheetReview({
    required this.frame,
    required this.template,
    required this.answerByQ,
    required this.keyByQ,
    required this.flaggedQuestions,
    required this.multipleQuestions,
    required this.hasAnswerKey,
    required this.setName,
    required this.studentLabel,
    required this.page,
    required this.correctCount,
    required this.wrongCount,
    required this.blankCount,
    required this.flaggedCount,
    required this.scoreHundredths,
    required this.maxScoreHundredths,
    required this.fromGallery,
    this.croppedImage,
    this.warpedPngBytes,
    this.cachedDeepInkPngBytes,
    this.originalPhotoBytes,
    this.useDeepInk = false,
    this.savedScanId,
    this.matchedStudent,
    this.rejectMessage,
  });

  final OmrFrameResult frame;
  final SheetTemplate template;
  final ui.Image? croppedImage;
  final Uint8List? warpedPngBytes;
  final Uint8List? cachedDeepInkPngBytes;
  final Uint8List? originalPhotoBytes;
  final bool useDeepInk;
  final int? savedScanId;
  final ExamStudent? matchedStudent;
  final String studentLabel;
  final int page;
  final String setName;
  final bool hasAnswerKey;
  final Map<int, List<int>> answerByQ;
  final Map<int, ({Set<int> opts, bool cancelled})> keyByQ;
  final Set<int> flaggedQuestions;
  final Set<int> multipleQuestions;
  final int correctCount;
  final int wrongCount;
  final int blankCount;
  final int flaggedCount;
  final int scoreHundredths;
  final int maxScoreHundredths;
  final String? rejectMessage;
  final bool fromGallery;

  bool get isRejected => rejectMessage != null;

  _CapturedSheetReview copyWith({
    ui.Image? croppedImage,
    Uint8List? cachedDeepInkPngBytes,
    bool? useDeepInk,
    int? savedScanId,
    ExamStudent? matchedStudent,
    String? studentLabel,
    String? setName,
    bool? hasAnswerKey,
    Map<int, List<int>>? answerByQ,
    Map<int, ({Set<int> opts, bool cancelled})>? keyByQ,
    Set<int>? flaggedQuestions,
    Set<int>? multipleQuestions,
    int? correctCount,
    int? wrongCount,
    int? blankCount,
    int? flaggedCount,
    int? scoreHundredths,
    int? maxScoreHundredths,
  }) {
    return _CapturedSheetReview(
      frame: frame,
      template: template,
      croppedImage: croppedImage ?? this.croppedImage,
      warpedPngBytes: warpedPngBytes,
      cachedDeepInkPngBytes:
          cachedDeepInkPngBytes ?? this.cachedDeepInkPngBytes,
      originalPhotoBytes: originalPhotoBytes,
      useDeepInk: useDeepInk ?? this.useDeepInk,
      savedScanId: savedScanId ?? this.savedScanId,
      matchedStudent: matchedStudent ?? this.matchedStudent,
      studentLabel: studentLabel ?? this.studentLabel,
      page: page,
      setName: setName ?? this.setName,
      hasAnswerKey: hasAnswerKey ?? this.hasAnswerKey,
      answerByQ: answerByQ ?? this.answerByQ,
      keyByQ: keyByQ ?? this.keyByQ,
      flaggedQuestions: flaggedQuestions ?? this.flaggedQuestions,
      multipleQuestions: multipleQuestions ?? this.multipleQuestions,
      correctCount: correctCount ?? this.correctCount,
      wrongCount: wrongCount ?? this.wrongCount,
      blankCount: blankCount ?? this.blankCount,
      flaggedCount: flaggedCount ?? this.flaggedCount,
      scoreHundredths: scoreHundredths ?? this.scoreHundredths,
      maxScoreHundredths: maxScoreHundredths ?? this.maxScoreHundredths,
      rejectMessage: rejectMessage,
      fromGallery: fromGallery,
    );
  }
}

class _ScannerScreenState extends ConsumerState<ScannerScreen>
    with WidgetsBindingObserver {
  CameraController? _cameraController;
  bool _cameraReady = false;
  String? _cameraError;
  bool _torchOn = false;
  bool _autoCapture = true;
  bool _isProcessingFrame = false;
  bool _isCapturingPhoto = false;
  bool _isProcessingImport = false;
  bool _isSwitchingMode = false;
  bool _pausedForDialog = false;
  bool _showDebugOverlay = false;

  final LiveCaptureStabilityTracker _stability = LiveCaptureStabilityTracker(
    requiredHoldMs: 500,
  );
  AudioPlayer? _audioPlayer;

  OmrLiveFrameResult? _liveResult;
  double _stableProgress = 0.0;
  OmrFrameResult? _latestFrame;
  String _guidance = 'Point camera at OMR sheet';
  int _sessionScannedCount = 0;

  _CapturedSheetReview? _activeReview;
  ui.Image? _retiredReviewImage;

  List<Uint8List> _galleryQueueBytes = const [];
  int _galleryIndex = 0;

  bool get _isReviewing => _activeReview != null;
  bool get _isBusy =>
      _isCapturingPhoto || _isProcessingImport || _isSwitchingMode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCameraAndWorker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _stopLiveStream();
    } else if (state == AppLifecycleState.resumed &&
        _cameraReady &&
        !_isReviewing &&
        !_isBusy &&
        !_pausedForDialog) {
      _startLiveStreamIfReady();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _activeReview?.croppedImage?.dispose();
    _retiredReviewImage?.dispose();
    _cameraController?.dispose();
    _audioPlayer?.dispose();
    super.dispose();
  }

  Future<void> _initCameraAndWorker() async {
    try {
      await ref.read(scannerControllerProvider.notifier).warmUpScanner();
    } catch (_) {}

    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (!isMobile) {
      if (mounted) {
        setState(() {
          _cameraError = kIsWeb
              ? 'Live camera scanner runs on Android / iOS native builds.'
              : 'Live camera preview runs on mobile. Use Upload Photo below to scan OMR sheet images.';
        });
      }
      return;
    }

    try {
      final perm = await Permission.camera.request();
      if (!perm.isGranted) {
        if (mounted) {
          setState(
            () => _cameraError = 'Camera permission is required to scan sheets.',
          );
        }
        return;
      }

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() => _cameraError = 'No camera detected on this device.');
        }
        return;
      }

      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final ctrl = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      _cameraController = ctrl;
      setState(() => _cameraReady = true);

      await _startLiveStreamIfReady();
    } catch (e) {
      if (mounted) {
        setState(() => _cameraError = 'Camera init error: $e');
      }
    }
  }

  Future<void> _startLiveStreamIfReady() async {
    final ctrl = _cameraController;
    if (!mounted ||
        ctrl == null ||
        !_cameraReady ||
        !ctrl.value.isInitialized ||
        _isReviewing ||
        _isBusy ||
        _pausedForDialog) {
      return;
    }
    if (ctrl.supportsImageStreaming() && !ctrl.value.isStreamingImages) {
      try {
        await ctrl.startImageStream(_onCameraFrame);
      } catch (_) {}
    }
  }

  Future<void> _stopLiveStream() async {
    final ctrl = _cameraController;
    if (ctrl != null &&
        ctrl.value.isInitialized &&
        ctrl.value.isStreamingImages) {
      try {
        await ctrl.stopImageStream();
      } catch (_) {}
    }
  }

  void _onCameraFrame(CameraImage image) {
    if (_isProcessingFrame ||
        _isBusy ||
        _pausedForDialog ||
        _isReviewing ||
        !mounted) {
      return;
    }
    final exam = ref.read(examStreamProvider(widget.examId)).value;
    if (exam == null) return;

    _isProcessingFrame = true;
    final plane = image.planes.first;
    final isBgra = image.planes.length == 1 && plane.bytesPerPixel == 4;
    final bytesCopy = Uint8List.fromList(plane.bytes);
    final hasYuvPlanes = !isBgra && image.planes.length >= 3;
    final uBytes =
        hasYuvPlanes ? Uint8List.fromList(image.planes[1].bytes) : null;
    final vBytes =
        hasYuvPlanes ? Uint8List.fromList(image.planes[2].bytes) : null;
    final sensorOri = _cameraController?.description.sensorOrientation ?? 90;

    final input = OmrCameraFrameInput(
      bytes: bytesCopy,
      uBytes: uBytes,
      vBytes: vBytes,
      width: image.width,
      height: image.height,
      rowStride: plane.bytesPerRow,
      uvRowStride: hasYuvPlanes ? image.planes[1].bytesPerRow : 0,
      uvPixelStride: hasYuvPlanes ? (image.planes[1].bytesPerPixel ?? 1) : 1,
      sensorOrientationDegrees: sensorOri,
      isBgra: isBgra,
    );

    _processLivePreviewFrame(exam, input);
  }

  Future<void> _processLivePreviewFrame(
    Exam exam,
    OmrCameraFrameInput input,
  ) async {
    try {
      final layout = _layoutForExam(exam);
      final processor = ref.read(scannerControllerProvider.notifier).processor;
      final live = await processor.detectLiveFrame(input, layout: layout);
      if (!mounted || _pausedForDialog || _isBusy || _isReviewing) return;

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final update = _stability.update(
        _toEngineLiveDetection(live),
        nowMs,
      );

      setState(() {
        _liveResult = live;
        _stableProgress = _autoCapture ? update.stableProgress : 0.0;
        _guidance = update.statusMessage;
      });

      if (_autoCapture && update.shouldCapture) {
        await _captureAndScanFullRes(exam);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _guidance = 'Preview error: $e');
      }
    } finally {
      _isProcessingFrame = false;
    }
  }

  Future<void> _captureAndScanFullRes(Exam exam) async {
    final ctrl = _cameraController;
    if (ctrl == null ||
        !_cameraReady ||
        _isBusy ||
        _pausedForDialog ||
        _isReviewing) {
      return;
    }

    _isCapturingPhoto = true;
    final capturedQuad = _liveResult?.quadNormalized
        .map((p) => Point2D(p.x, p.y))
        .toList(growable: false);

    try {
      if (mounted) {
        setState(() {
          _guidance = 'Capturing sheet';
          _stableProgress = 0.0;
        });
      }
      await _stopLiveStream();
      final xfile = await ctrl.takePicture();
      final photoBytes = await xfile.readAsBytes();
      _stability.markCaptured(
        DateTime.now().millisecondsSinceEpoch,
        capturedQuad,
      );

      if (!mounted) return;
      setState(() => _guidance = 'Aligning & scoring sheet');

      final layout = _layoutForExam(exam);
      final processor = ref.read(scannerControllerProvider.notifier).processor;
      final res = await processor.processEncodedImage(
        photoBytes,
        layout: layout,
        expectedExamCode: exam.code,
        encodeWarpedPng: true,
      );
      if (!mounted) return;

      await _presentProcessedSheet(
        exam: exam,
        layout: layout,
        res: res,
        originalPhotoBytes: photoBytes,
        fromGallery: false,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _guidance = 'Capture failed: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Capture failed: $e')),
        );
      }
    } finally {
      _isCapturingPhoto = false;
      if (!_isReviewing && !_pausedForDialog) {
        await _startLiveStreamIfReady();
      }
    }
  }

  Future<void> _importFromGallery(Exam exam) async {
    await _stopLiveStream();
    setState(() {
      _pausedForDialog = true;
      _isProcessingImport = true;
    });
    try {
      final List<Uint8List> selectedBytes;
      if (widget.pickGalleryImagesOverride != null) {
        selectedBytes = await widget.pickGalleryImagesOverride!();
      } else {
        final picked = await ImagePicker().pickMultiImage();
        selectedBytes = [
          for (final x in picked) await x.readAsBytes(),
        ];
      }
      if (!mounted) return;
      if (selectedBytes.isEmpty) return;

      _galleryQueueBytes = selectedBytes;
      _galleryIndex = 0;
      await _processGalleryItemAt(exam, 0);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Photo import failed: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingImport = false;
          _pausedForDialog = false;
        });
      }
      if (!_isReviewing) {
        await _startLiveStreamIfReady();
      }
    }
  }

  Future<void> _processGalleryItemAt(Exam exam, int index) async {
    if (index < 0 || index >= _galleryQueueBytes.length) return;
    if (mounted) {
      setState(() {
        _isProcessingImport = true;
        _guidance =
            'Aligning & scoring photo ${index + 1}/${_galleryQueueBytes.length}';
      });
    }
    try {
      final bytes = _galleryQueueBytes[index];
      final layout = _layoutForExam(exam);
      final processor = ref.read(scannerControllerProvider.notifier).processor;
      final res = await processor.processEncodedImage(
        bytes,
        layout: layout,
        expectedExamCode: exam.code,
        encodeWarpedPng: true,
      );
      if (!mounted) return;
      await _presentProcessedSheet(
        exam: exam,
        layout: layout,
        res: res,
        originalPhotoBytes: bytes,
        fromGallery: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isProcessingImport = false);
      }
    }
  }

  Future<void> _presentProcessedSheet({
    required Exam exam,
    required SheetLayout layout,
    required OmrFrameResult res,
    required Uint8List originalPhotoBytes,
    required bool fromGallery,
  }) async {
    final template = SheetTemplate.fromSheetLayout(layout, scale: 2.5);

    if (!res.isUsableWarp || res.warpedGrayBytes == null) {
      _setActiveReview(
        _CapturedSheetReview(
          frame: res,
          template: template,
          originalPhotoBytes: originalPhotoBytes,
          answerByQ: const {},
          keyByQ: const {},
          flaggedQuestions: const {},
          multipleQuestions: const {},
          hasAnswerKey: false,
          setName: exam.setCount > 0 ? 'A' : 'none',
          studentLabel: 'Scan Rejected',
          page: 1,
          correctCount: 0,
          wrongCount: 0,
          blankCount: exam.questionCount,
          flaggedCount: 0,
          scoreHundredths: 0,
          maxScoreHundredths: 0,
          rejectMessage: res.instruction,
          fromGallery: fromGallery,
        ),
        latestFrame: res,
        guidance: res.instruction,
      );
      return;
    }

    final controller = ref.read(scannerControllerProvider.notifier);
    final pngBytes = res.warpedPngBytes ??
        await controller.processor.encodeGrayToPng(
          res.warpedGrayBytes!,
          width: res.warpedWidth > 0 ? res.warpedWidth : template.warpedWidth,
          height:
              res.warpedHeight > 0 ? res.warpedHeight : template.warpedHeight,
        );
    final useInk = res.lowLight && res.deepInkPngBytes != null;
    final displayBytes = useInk ? res.deepInkPngBytes! : pngBytes;
    final croppedImage = await _decodeUiImage(displayBytes);
    final gradingCtx = await controller.loadExamGradingContext(exam.id);
    if (!mounted) {
      croppedImage.dispose();
      return;
    }

    final page = res.codePayload?.page ?? 1;
    final setName =
        _resolveSetName(exam, res.setClassification, gradingCtx.keysBySet);

    final answerByQ = <int, List<int>>{};
    final flaggedQuestions = <int>{};
    final multipleQuestions = <int>{};
    for (final q in res.questions) {
      answerByQ[q.questionNumber] = List<int>.from(q.detectedOptions);
      if (q.flag != AnswerFlag.none) {
        flaggedQuestions.add(q.questionNumber);
      }
      if (q.detectedOptions.length > 1 || q.flag == AnswerFlag.multiple) {
        multipleQuestions.add(q.questionNumber);
      }
    }

    final stats = _computeOverlayStats(
      exam: exam,
      answerByQ: answerByQ,
      flaggedQuestions: flaggedQuestions,
      multipleQuestions: multipleQuestions,
      setName: setName,
      keysBySet: gradingCtx.keysBySet,
      sections: gradingCtx.sections,
    );

    ExamStudent? matchedEs;
    if (res.codePayload != null) {
      matchedEs = await controller.findExamStudentByCode(
        examId: exam.id,
        studentCode: res.codePayload!.studentCode,
      );
    }

    var studentLabel = 'Tap to Assign Student';
    int? savedScanId;

    if (matchedEs != null && !matchedEs.isSpare) {
      var shouldSave = true;
      final existing = await controller.findExistingScan(
        examId: exam.id,
        examStudentId: matchedEs.id,
        page: page,
      );
      if (existing != null && mounted) {
        _pausedForDialog = true;
        final replace = await showAppConfirmDialog(
          context: context,
          title: 'Sheet already scanned',
          message:
              '${matchedEs.snapshotName.isEmpty ? matchedEs.code : matchedEs.snapshotName} '
              '(Page $page) was already scanned. Replace it or preview without saving?',
          confirmLabel: 'Replace & Save',
          cancelLabel: 'Keep Old Scan',
          barrierDismissible: false,
        );
        _pausedForDialog = false;
        shouldSave = replace;
      }

      studentLabel = matchedEs.snapshotName.isNotEmpty
          ? '${matchedEs.snapshotPin} · ${matchedEs.snapshotName}'
          : matchedEs.code;

      if (shouldSave) {
        final saveRes = await controller.saveScannedSheet(
          exam: exam,
          frameResult: res,
          pngBytes: pngBytes,
          originalPhotoBytes: originalPhotoBytes,
          explicitExamStudentId: matchedEs.id,
          explicitPage: page,
          replaceExisting: true,
        );
        savedScanId = saveRes.scanId;
        await _playSuccessFeedback();
        if (mounted) {
          setState(() => _sessionScannedCount++);
        }
      } else {
        studentLabel = '$studentLabel (Preview)';
      }
    } else if (matchedEs != null && matchedEs.isSpare) {
      studentLabel = 'Spare (${matchedEs.code}) — Assign';
    }

    if (!mounted) {
      croppedImage.dispose();
      return;
    }

    _setActiveReview(
      _CapturedSheetReview(
        frame: res,
        template: template,
        croppedImage: croppedImage,
        warpedPngBytes: pngBytes,
        cachedDeepInkPngBytes: res.deepInkPngBytes,
        originalPhotoBytes: originalPhotoBytes,
        useDeepInk: useInk,
        savedScanId: savedScanId,
        matchedStudent: matchedEs,
        studentLabel: studentLabel,
        page: page,
        setName: setName,
        hasAnswerKey: stats.hasAnswerKey,
        answerByQ: answerByQ,
        keyByQ: stats.keyByQ,
        flaggedQuestions: flaggedQuestions,
        multipleQuestions: multipleQuestions,
        correctCount: stats.correct,
        wrongCount: stats.wrong,
        blankCount: stats.blank,
        flaggedCount: flaggedQuestions.length,
        scoreHundredths: stats.scoreHundredths,
        maxScoreHundredths: stats.maxScoreHundredths,
        fromGallery: fromGallery,
      ),
      latestFrame: res,
      guidance: 'Inspect cropped sheet and tap Next',
    );
  }

  void _setActiveReview(
    _CapturedSheetReview? next, {
    OmrFrameResult? latestFrame,
    String? guidance,
  }) {
    final prevImg = _activeReview?.croppedImage;
    setState(() {
      _activeReview = next;
      if (latestFrame != null) _latestFrame = latestFrame;
      if (guidance != null) _guidance = guidance;
    });
    if (prevImg != null && prevImg != next?.croppedImage) {
      if (_retiredReviewImage != null && _retiredReviewImage != prevImg) {
        _retiredReviewImage!.dispose();
      }
      _retiredReviewImage = prevImg;
    }
  }

  Future<void> _setEnhanceMode(bool wantDeepInk) async {
    final review = _activeReview;
    if (review == null || review.useDeepInk == wantDeepInk || _isSwitchingMode) {
      return;
    }
    final deepColor = review.warpedPngBytes;
    if (deepColor == null) return;

    var deepInk = review.cachedDeepInkPngBytes;
    if (wantDeepInk && deepInk == null) {
      setState(() => _isSwitchingMode = true);
      try {
        deepInk = await ref
            .read(scannerControllerProvider.notifier)
            .processor
            .renderDeepInkPng();
      } finally {
        if (mounted) setState(() => _isSwitchingMode = false);
      }
      if (!mounted || deepInk == null) return;
    }

    final targetBytes = wantDeepInk ? deepInk! : deepColor;
    final nextImg = await _decodeUiImage(targetBytes);
    if (!mounted) {
      nextImg.dispose();
      return;
    }
    _setActiveReview(
      review.copyWith(
        croppedImage: nextImg,
        cachedDeepInkPngBytes: deepInk,
        useDeepInk: wantDeepInk,
      ),
    );
  }

  Future<void> _openQuickRowFixSheet(Exam exam, int questionNumber) async {
    final review = _activeReview;
    if (review == null || review.croppedImage == null) return;
    final tq = review.template.questionByNumber(questionNumber);
    if (tq == null) return;

    final currentOpts = review.answerByQ[questionNumber] ?? const <int>[];
    final isFlagged = review.flaggedQuestions.contains(questionNumber);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _QuickRowFixSheet(
        exam: exam,
        review: review,
        question: tq,
        currentOptions: currentOpts,
        wasFlagged: isFlagged,
        onSelectOptions: (newOpts, status) async {
          Navigator.of(ctx).pop();
          await _applyRowCorrection(
            exam: exam,
            questionNumber: questionNumber,
            newOptions: newOpts,
            resolvedStatus: status,
          );
        },
      ),
    );
  }

  Future<void> _applyRowCorrection({
    required Exam exam,
    required int questionNumber,
    required List<int> newOptions,
    required String resolvedStatus,
  }) async {
    final review = _activeReview;
    if (review == null) return;

    final controller = ref.read(scannerControllerProvider.notifier);
    if (review.savedScanId != null) {
      await controller.correctQuestionAnswer(
        exam: exam,
        scanId: review.savedScanId!,
        questionNumber: questionNumber,
        finalOptions: newOptions,
        resolvedStatus: resolvedStatus,
      );
    }

    final nextAnswerByQ = <int, List<int>>{
      for (final e in review.answerByQ.entries) e.key: List<int>.from(e.value),
      questionNumber: List<int>.from(newOptions),
    };
    final nextFlagged = Set<int>.from(review.flaggedQuestions)
      ..remove(questionNumber);
    final nextMulti = Set<int>.from(review.multipleQuestions);
    if (resolvedStatus == 'multiple' || newOptions.length > 1) {
      nextMulti.add(questionNumber);
    } else {
      nextMulti.remove(questionNumber);
    }

    final gradingCtx = await controller.loadExamGradingContext(exam.id);
    if (!mounted) return;
    final stats = _computeOverlayStats(
      exam: exam,
      answerByQ: nextAnswerByQ,
      flaggedQuestions: nextFlagged,
      multipleQuestions: nextMulti,
      setName: review.setName,
      keysBySet: gradingCtx.keysBySet,
      sections: gradingCtx.sections,
    );

    _setActiveReview(
      review.copyWith(
        answerByQ: nextAnswerByQ,
        flaggedQuestions: nextFlagged,
        multipleQuestions: nextMulti,
        hasAnswerKey: stats.hasAnswerKey,
        keyByQ: stats.keyByQ,
        correctCount: stats.correct,
        wrongCount: stats.wrong,
        blankCount: stats.blank,
        flaggedCount: nextFlagged.length,
        scoreHundredths: stats.scoreHundredths,
        maxScoreHundredths: stats.maxScoreHundredths,
      ),
    );
  }

  Future<void> _assignStudentForReview(Exam exam) async {
    final review = _activeReview;
    if (review == null || review.warpedPngBytes == null) return;

    _pausedForDialog = true;
    try {
      final student = await _pickStudentDialog();
      if (student == null || !mounted) return;

      var page = review.page;
      if (exam.questionCount > AppConstants.maxQuestionsPerPage &&
          review.frame.codePayload == null) {
        final p = await showDialog<int>(
          context: context,
          builder: (ctx) => AppDialog(
            title: 'Select sheet page',
            content: const Text('Which page is this uploaded sheet?'),
            actions: [
              OutlinedButton(
                onPressed: () => Navigator.of(ctx).pop(1),
                child: const Text('Page 1 (Q1–100)'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(2),
                child: const Text('Page 2 (Q101–200)'),
              ),
            ],
          ),
        );
        if (p == null || !mounted) return;
        page = p;
      }

      final controller = ref.read(scannerControllerProvider.notifier);
      final saveRes = await controller.saveScannedSheet(
        exam: exam,
        frameResult: review.frame,
        pngBytes: review.warpedPngBytes!,
        originalPhotoBytes: review.originalPhotoBytes,
        explicitPage: page,
        replaceExisting: true,
      );
      await controller.assignScanToStudent(
        exam: exam,
        scanId: saveRes.scanId,
        student: student,
      );
      for (final q in review.frame.questions) {
        final editedOpts = review.answerByQ[q.questionNumber];
        if (editedOpts != null &&
            (!listEquals(editedOpts, q.detectedOptions) ||
                !review.flaggedQuestions.contains(q.questionNumber) &&
                    q.flag != AnswerFlag.none)) {
          await controller.correctQuestionAnswer(
            exam: exam,
            scanId: saveRes.scanId,
            questionNumber: q.questionNumber,
            finalOptions: editedOpts,
          );
        }
      }
      await _playSuccessFeedback();

      if (!mounted) return;
      if (review.savedScanId == null) {
        _sessionScannedCount++;
      }
      _setActiveReview(
        review.copyWith(
          savedScanId: saveRes.scanId,
          studentLabel: '${student.pin} · ${student.name}',
        ),
      );
    } finally {
      _pausedForDialog = false;
    }
  }

  Future<void> _changeReviewSet(Exam exam, String newSet) async {
    final review = _activeReview;
    if (review == null) return;
    final controller = ref.read(scannerControllerProvider.notifier);
    if (review.savedScanId != null) {
      await controller.correctSetLabel(
        exam: exam,
        scanId: review.savedScanId!,
        setLabel: newSet,
      );
    }
    final gradingCtx = await controller.loadExamGradingContext(exam.id);
    if (!mounted) return;
    final stats = _computeOverlayStats(
      exam: exam,
      answerByQ: review.answerByQ,
      flaggedQuestions: review.flaggedQuestions,
      multipleQuestions: review.multipleQuestions,
      setName: newSet,
      keysBySet: gradingCtx.keysBySet,
      sections: gradingCtx.sections,
    );
    _setActiveReview(
      review.copyWith(
        setName: newSet,
        hasAnswerKey: stats.hasAnswerKey,
        keyByQ: stats.keyByQ,
        correctCount: stats.correct,
        wrongCount: stats.wrong,
        blankCount: stats.blank,
        scoreHundredths: stats.scoreHundredths,
        maxScoreHundredths: stats.maxScoreHundredths,
      ),
    );
  }

  Future<void> _discardOrRetake(Exam exam) async {
    final review = _activeReview;
    if (review != null && review.savedScanId != null) {
      await ref
          .read(scannerControllerProvider.notifier)
          .undoScan(exam, review.savedScanId!);
      _sessionScannedCount = (_sessionScannedCount - 1).clamp(0, 999999);
    }
    _stability.reset();

    if (!mounted) return;
    final hasMoreGallery = _galleryQueueBytes.isNotEmpty &&
        _galleryIndex + 1 < _galleryQueueBytes.length;
    if (review?.fromGallery == true && hasMoreGallery) {
      _setActiveReview(null, guidance: 'Skipped sheet');
      _galleryIndex++;
      await _processGalleryItemAt(exam, _galleryIndex);
      return;
    }

    _galleryQueueBytes = const [];
    _galleryIndex = 0;
    _setActiveReview(null, guidance: 'Point camera at OMR sheet');
    await _startLiveStreamIfReady();
  }

  Future<void> _advanceNext(Exam exam) async {
    final review = _activeReview;
    if (review != null && !review.isRejected && review.savedScanId == null) {
      _pausedForDialog = true;
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AppDialog(
          title: 'Student not assigned',
          content: const Text(
            'This sheet has not been linked to a student PIN yet. Assign now before continuing?',
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop('skip'),
              child: const Text('Skip without saving'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('assign'),
              child: const Text('Assign student'),
            ),
          ],
        ),
      );
      _pausedForDialog = false;
      if (!mounted || action == null) return;
      if (action == 'assign') {
        await _assignStudentForReview(exam);
        if (_activeReview?.savedScanId == null) return;
      }
    }

    _stability.reset();
    if (!mounted) return;

    final nextIdx = _galleryIndex + 1;
    if (_galleryQueueBytes.isNotEmpty && nextIdx < _galleryQueueBytes.length) {
      _setActiveReview(null);
      _galleryIndex = nextIdx;
      await _processGalleryItemAt(exam, nextIdx);
      return;
    }

    _galleryQueueBytes = const [];
    _galleryIndex = 0;
    _setActiveReview(null, guidance: 'Ready for next sheet');
    await _startLiveStreamIfReady();
  }

  static Future<ui.Image> _decodeUiImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  static String _resolveSetName(
    Exam exam,
    SetClassification? sc,
    Map<String, Map<int, ({Set<int> opts, bool cancelled})>> keysBySet,
  ) {
    if (exam.setCount == 0) return 'none';
    if (sc != null && sc.status == SetReadStatus.valid && sc.setIndex != null) {
      return SheetLayout.setLabels[sc.setIndex!];
    }
    if (keysBySet.containsKey('A')) return 'A';
    if (keysBySet.isNotEmpty) return keysBySet.keys.first;
    return 'A';
  }

  static ({
    bool hasAnswerKey,
    Map<int, ({Set<int> opts, bool cancelled})> keyByQ,
    int correct,
    int wrong,
    int blank,
    int scoreHundredths,
    int maxScoreHundredths,
  }) _computeOverlayStats({
    required Exam exam,
    required Map<int, List<int>> answerByQ,
    required Set<int> flaggedQuestions,
    required Set<int> multipleQuestions,
    required String setName,
    required Map<String, Map<int, ({Set<int> opts, bool cancelled})>>
        keysBySet,
    required List<SectionMarkingSpec> sections,
  }) {
    final rawKey = keysBySet[setName] ??
        (exam.setCount == 0 ? keysBySet['none'] : null) ??
        const <int, ({Set<int> opts, bool cancelled})>{};

    final hasKey = rawKey.isNotEmpty;
    if (!hasKey) {
      var marked = 0;
      var blank = 0;
      for (var q = 1; q <= exam.questionCount; q++) {
        final opts = answerByQ[q] ?? const [];
        if (opts.isEmpty) {
          blank++;
        } else if (!flaggedQuestions.contains(q)) {
          marked++;
        }
      }
      return (
        hasAnswerKey: false,
        keyByQ: const {},
        correct: marked,
        wrong: 0,
        blank: blank,
        scoreHundredths: 0,
        maxScoreHundredths: 0,
      );
    }

    final keyEntries = {
      for (final e in rawKey.entries)
        e.key: AnswerKeyEntry(
          question: e.key,
          correctOptions: e.value.opts,
          cancelled: e.value.cancelled,
        ),
    };
    final ansEntries = {
      for (var q = 1; q <= exam.questionCount; q++)
        q: StudentAnswerInput(
          question: q,
          finalOptions: answerByQ[q] ?? const [],
          flag: flaggedQuestions.contains(q)
              ? (multipleQuestions.contains(q)
                  ? AnswerFlag.multiple
                  : AnswerFlag.doubtful)
              : AnswerFlag.none,
        ),
    };
    final summary = ExamScorer.score(
      questionCount: exam.questionCount,
      sections: sections,
      answerKeyByQuestion: keyEntries,
      answersByQuestion: ansEntries,
    );

    var correct = 0;
    var wrong = 0;
    var blank = 0;
    for (final d in summary.details) {
      if (flaggedQuestions.contains(d.question)) continue;
      if (d.outcome == QuestionScoreOutcome.correct ||
          d.outcome == QuestionScoreOutcome.cancelledFullMarks) {
        correct++;
      } else if (d.outcome == QuestionScoreOutcome.wrong) {
        wrong++;
      } else {
        blank++;
      }
    }

    return (
      hasAnswerKey: true,
      keyByQ: rawKey,
      correct: correct,
      wrong: wrong,
      blank: blank,
      scoreHundredths: summary.scoreHundredths,
      maxScoreHundredths: summary.maxScoreHundredths,
    );
  }

  Future<Student?> _pickStudentDialog() async {
    final db = ref.read(appDatabaseProvider);
    final students =
        await ref.read(studentRepositoryProvider).getAllStudents();
    final scans = await (db.select(db.scans)
          ..where((t) => t.examId.equals(widget.examId)))
        .get();
    final examStudents = await (db.select(db.examStudents)
          ..where((t) => t.examId.equals(widget.examId)))
        .get();
    final scannedEsIds = scans
        .map((s) => s.examStudentId)
        .whereType<int>()
        .toSet();
    final scannedStudentIds = {
      for (final es in examStudents)
        if (es.studentId != null && scannedEsIds.contains(es.id)) es.studentId!,
    };
    if (!mounted) return null;
    return showDialog<Student>(
      context: context,
      builder: (ctx) => _StudentPickerDialog(
        students: students,
        scannedStudentIds: scannedStudentIds,
      ),
    );
  }

  Future<void> _playSuccessFeedback() async {
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    if (bindingName.contains('Test')) return;
    try {
      _audioPlayer ??= AudioPlayer();
      await _audioPlayer!.play(AssetSource('sounds/beep.wav'));
    } catch (_) {}
    try {
      if (await Vibration.hasVibrator()) {
        await Vibration.vibrate(duration: 90);
      } else {
        await HapticFeedback.mediumImpact();
      }
    } catch (_) {
      await HapticFeedback.mediumImpact();
    }
  }

  Future<void> _toggleTorch() async {
    final ctrl = _cameraController;
    if (ctrl == null || !_cameraReady) return;
    final next = !_torchOn;
    try {
      await ctrl.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _torchOn = next);
    } catch (_) {}
  }

  static SheetLayout _layoutForExam(Exam exam) => SheetLayout(
        questionCount: exam.questionCount,
        optionCount: exam.optionCount,
        setCount: exam.setCount,
        codeType: SheetCodeType.fromDb(exam.codeType),
        includePhoto: exam.includePhoto,
        version: exam.layoutVersion,
      );

  double _previewAspectRatio(BuildContext context, CameraController ctrl) {
    final raw = ctrl.value.aspectRatio;
    if (raw <= 0) return 3.0 / 4.0;
    final portraitScreen =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    return portraitScreen ? (1.0 / raw) : raw;
  }

  @override
  Widget build(BuildContext context) {
    final examAsync = ref.watch(examStreamProvider(widget.examId));
    final scansAsync = ref.watch(examScansStreamProvider(widget.examId));

    return AsyncBody<Exam?>(
      value: examAsync,
      builder: (exam) {
        if (exam == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Scanner')),
            body: const EmptyStateView(
              icon: LucideIcons.scanLine,
              title: 'Exam not found',
              subtitle: 'Unable to open scanner.',
            ),
          );
        }

        final totalScanned = scansAsync.value?.length ?? _sessionScannedCount;
        final review = _activeReview;

        if (review != null) {
          return Scaffold(
            backgroundColor: AppTheme.canvas,
            body: _CroppedReviewBody(
              exam: exam,
              review: review,
              galleryTotal: _galleryQueueBytes.length,
              galleryIndex: _galleryIndex,
              sessionScannedCount: _sessionScannedCount,
              showDebugOverlay: _showDebugOverlay,
              isBusy: _isBusy,
              onBack: () => Navigator.of(context).maybePop(),
              onToggleDebug: () =>
                  setState(() => _showDebugOverlay = !_showDebugOverlay),
              onChangeEnhanceMode: _setEnhanceMode,
              onAssignStudent: () => _assignStudentForReview(exam),
              onSelectSet: (s) => _changeReviewSet(exam, s),
              onTapQuestion: (q) => _openQuickRowFixSheet(exam, q),
              onRetake: () => _discardOrRetake(exam),
              onNext: () => _advanceNext(exam),
            ),
          );
        }

        return Scaffold(
          backgroundColor: const Color(0xFF0E1117),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0E1117),
            foregroundColor: Colors.white,
            iconTheme: const IconThemeData(color: Colors.white, size: 20),
            titleTextStyle: const TextStyle(
              fontFamily: 'ValanceSans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(exam.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  '${exam.questionCount}Q • $totalScanned scanned',
                  style: AppTheme.tabular(
                    const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              if (_cameraReady)
                IconButton(
                  tooltip: _autoCapture ? 'Auto-capture ON' : 'Manual capture',
                  icon: Icon(
                    _autoCapture ? LucideIcons.zap : LucideIcons.hand,
                    color: _autoCapture
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFF9CA3AF),
                  ),
                  onPressed: () {
                    setState(() {
                      _autoCapture = !_autoCapture;
                      _stableProgress = 0.0;
                    });
                  },
                ),
              if (_cameraReady)
                IconButton(
                  tooltip: 'Flashlight',
                  icon: Icon(
                    _torchOn ? LucideIcons.flashlight : LucideIcons.flashlightOff,
                    color: _torchOn ? Colors.amberAccent : Colors.white70,
                  ),
                  onPressed: _toggleTorch,
                ),
              IconButton(
                tooltip: 'Diagnostics',
                icon: Icon(
                  LucideIcons.activity,
                  color: _showDebugOverlay
                      ? const Color(0xFF60A5FA)
                      : Colors.white70,
                ),
                onPressed: () =>
                    setState(() => _showDebugOverlay = !_showDebugOverlay),
              ),
              IconButton(
                tooltip: 'Review queue',
                icon: const Icon(LucideIcons.listChecks, color: Colors.white70),
                onPressed: () => context.push('/exams/${exam.id}/review'),
              ),
            ],
          ),
          body: _buildCameraBody(context, exam, totalScanned),
        );
      },
    );
  }

  Widget _buildCameraBody(BuildContext context, Exam exam, int totalScanned) {
    final liveQuad = _liveResult?.quadNormalized ?? const <LayoutPoint>[];
    final isReadyLive =
        (_liveResult?.pageFound ?? false) &&
        (_liveResult?.isQualityAcceptable ?? false);

    return Column(
      children: [
        // Live optical readout bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.xs,
          ),
          decoration: BoxDecoration(
            color: isReadyLive
                ? const Color(0xFF14532D)
                : const Color(0xFF161B24),
            border: const Border(
              top: BorderSide(color: Color(0xFF252B36)),
              bottom: BorderSide(color: Color(0xFF252B36)),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isReadyLive
                          ? const Color(0xFF4ADE80)
                          : const Color(0xFF9CA3AF),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Flexible(
                    child: Text(
                      _guidance,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
              if (_stableProgress > 0.0 && _stableProgress < 1.0) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: _stableProgress,
                    minHeight: 3,
                    backgroundColor: Colors.white12,
                    color: const Color(0xFF4ADE80),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_cameraReady && _cameraController != null)
                Center(
                  child: AspectRatio(
                    aspectRatio:
                        _previewAspectRatio(context, _cameraController!),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CameraPreview(_cameraController!),
                        CustomPaint(
                          painter: _PageOutlinePainter(
                            quadNormalized: liveQuad,
                            isReady: isReadyLive,
                            progress: _stableProgress,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.xl),
                    child: Container(
                      padding: const EdgeInsets.all(AppSpace.lg),
                      constraints: const BoxConstraints(maxWidth: 340),
                      decoration: BoxDecoration(
                        color: const Color(0xFF161B24),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: const Color(0xFF28303E)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.scanLine,
                            size: 32,
                            color: Color(0xFF9CA3AF),
                          ),
                          const SizedBox(height: AppSpace.sm),
                          Text(
                            _cameraError ?? 'Initializing camera',
                            style: const TextStyle(
                              color: Color(0xFFD1D5DB),
                              fontSize: 13.5,
                              height: 1.45,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_isBusy)
                Container(
                  color: Colors.black54,
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: AppSpace.sm),
                        Text(
                          'Aligning & grading sheet',
                          style: TextStyle(color: Colors.white, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_showDebugOverlay &&
                  (_latestFrame != null || _liveResult != null))
                Positioned(
                  left: 12,
                  top: 12,
                  right: 12,
                  child: _DebugInfoCard(
                    result: _latestFrame,
                    live: _liveResult,
                  ),
                ),
            ],
          ),
        ),
        // Bottom capture dock
        Container(
          decoration: const BoxDecoration(
            color: Color(0xFF161A22),
            border: Border(top: BorderSide(color: Color(0xFF262C38))),
          ),
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.xs,
            AppSpace.md,
            AppSpace.md,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => context.push('/exams/${exam.id}/review'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E2430),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(color: const Color(0xFF313A4A)),
                        ),
                        child: Text(
                          'Scanned: $totalScanned',
                          style: AppTheme.tabular(
                            const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (_cameraReady)
                      GestureDetector(
                        onTap: () => setState(() {
                          _autoCapture = !_autoCapture;
                          _stableProgress = 0.0;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _autoCapture
                                ? const Color(0xFF14532D)
                                : const Color(0xFF1E2430),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: _autoCapture
                                  ? const Color(0xFF22C55E)
                                  : const Color(0xFF313A4A),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _autoCapture
                                    ? LucideIcons.zap
                                    : LucideIcons.hand,
                                size: 14,
                                color: _autoCapture
                                    ? const Color(0xFF4ADE80)
                                    : const Color(0xFF9CA3AF),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _autoCapture ? 'Auto capture ON' : 'Manual capture',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: _autoCapture
                                      ? const Color(0xFF4ADE80)
                                      : const Color(0xFFD1D5DB),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          shape: const StadiumBorder(),
                          backgroundColor: const Color(0xFF1E2430),
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFF313A4A)),
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed:
                            _isBusy ? null : () => _importFromGallery(exam),
                        icon: const Icon(LucideIcons.images, size: 18),
                        label: const Text('Upload Photo'),
                      ),
                    ),
                    if (_cameraReady) ...[
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            shape: const StadiumBorder(),
                            backgroundColor: AppTheme.primary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: _isBusy
                              ? null
                              : () => _captureAndScanFullRes(exam),
                          icon: const Icon(LucideIcons.camera, size: 18),
                          label: const Text('Capture'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CroppedReviewBody extends StatelessWidget {
  const _CroppedReviewBody({
    required this.exam,
    required this.review,
    required this.galleryTotal,
    required this.galleryIndex,
    required this.sessionScannedCount,
    required this.showDebugOverlay,
    required this.isBusy,
    required this.onBack,
    required this.onToggleDebug,
    required this.onChangeEnhanceMode,
    required this.onAssignStudent,
    required this.onSelectSet,
    required this.onTapQuestion,
    required this.onRetake,
    required this.onNext,
  });

  final Exam exam;
  final _CapturedSheetReview review;
  final int galleryTotal;
  final int galleryIndex;
  final int sessionScannedCount;
  final bool showDebugOverlay;
  final bool isBusy;
  final VoidCallback onBack;
  final VoidCallback onToggleDebug;
  final ValueChanged<bool> onChangeEnhanceMode;
  final VoidCallback onAssignStudent;
  final void Function(String setLabel) onSelectSet;
  final ValueChanged<int> onTapQuestion;
  final VoidCallback onRetake;
  final VoidCallback onNext;

  static const Color _green = AppTheme.emerald;
  static const Color _red = AppTheme.danger;
  static const Color _yellow = AppTheme.warning;

  List<({int q, bool isFlag, bool isWrong})> _issueQuestions() {
    final items = <({int q, bool isFlag, bool isWrong})>[];
    for (var q = 1; q <= exam.questionCount; q++) {
      final isFlag = review.flaggedQuestions.contains(q);
      final opts = review.answerByQ[q] ?? const <int>[];
      final key = review.keyByQ[q];
      var isWrong = false;
      if (!isFlag &&
          review.hasAnswerKey &&
          key != null &&
          !key.cancelled &&
          opts.isNotEmpty) {
        if (opts.length != 1 || !key.opts.contains(opts.first)) {
          isWrong = true;
        }
      }
      if (isFlag || isWrong) {
        items.add((q: q, isFlag: isFlag, isWrong: isWrong));
      }
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final hasNextGallery =
        galleryTotal > 0 && galleryIndex + 1 < galleryTotal;
    final sheetTitle = review.fromGallery && galleryTotal > 0
        ? 'Sheet ${galleryIndex + 1} of $galleryTotal'
        : 'Sheet ${math.max(1, sessionScannedCount)} of ${math.max(1, sessionScannedCount)}';
    final nextButtonText = review.fromGallery && hasNextGallery
        ? 'Next (${galleryIndex + 2} / $galleryTotal)  ->'
        : 'Next  ->';

    if (review.isRejected || review.croppedImage == null) {
      return SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                AppSpace.sm,
                AppSpace.xs,
                AppSpace.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sheetTitle,
                          style: AppTheme.tabular(
                            Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Alignment failed — capture whole border clearly',
                          style: TextStyle(
                            color: AppTheme.danger,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Diagnostics',
                    icon: const Icon(LucideIcons.activity),
                    onPressed: onToggleDebug,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(AppSpace.sm),
                decoration: BoxDecoration(
                  color: AppTheme.dangerSoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: AppTheme.danger.withValues(alpha: 0.25),
                  ),
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.triangleAlert,
                          size: 48,
                          color: AppTheme.danger,
                        ),
                        const SizedBox(height: AppSpace.sm),
                        Text(
                          review.rejectMessage ?? 'Sheet border not detected',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (showDebugOverlay) ...[
                          const SizedBox(height: AppSpace.md),
                          _DebugInfoCard(result: review.frame),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                AppSpace.xs,
                AppSpace.md,
                AppSpace.md,
              ),
              child: FilledButton(
                onPressed: isBusy ? null : onRetake,
                child: Text(
                  hasNextGallery ? 'Skip / Next  ->' : 'Retake Photo',
                ),
              ),
            ),
          ],
        ),
      );
    }

    final issues = _issueQuestions();
    final subtitleText = review.flaggedCount > 0
        ? 'Pinch to zoom · tap a yellow row or jump chip below'
        : 'Pinch to zoom · tap any row to edit';

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Clean top header
          Container(
            color: AppTheme.surface,
            padding: const EdgeInsets.fromLTRB(
              AppSpace.md,
              AppSpace.sm,
              AppSpace.xs,
              AppSpace.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sheetTitle,
                            style: AppTheme.tabular(
                              Theme.of(context).textTheme.headlineSmall,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitleText,
                            style: Theme.of(context).textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (exam.setCount > 0)
                      AppActionMenu<String>(
                        tooltip: 'Paper set',
                        onSelected: onSelectSet,
                        entries: SheetLayout.setLabels
                            .take(exam.setCount)
                            .map(
                              (s) => AppMenuEntry(
                                value: s,
                                label: 'Set $s',
                                icon: review.setName == s
                                    ? LucideIcons.circleCheck
                                    : LucideIcons.circle,
                              ),
                            )
                            .toList(),
                        child: Container(
                          margin: const EdgeInsets.only(right: AppSpace.xxs),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.primarySoft,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: AppTheme.primary.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Set ${review.setName}',
                                style: const TextStyle(
                                  color: AppTheme.primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(
                                LucideIcons.chevronDown,
                                size: 15,
                                color: AppTheme.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip:
                          review.savedScanId != null ? 'Undo & retake' : 'Retake',
                      icon: const Icon(LucideIcons.refreshCw),
                      onPressed: isBusy ? null : onRetake,
                    ),
                    IconButton(
                      tooltip: 'Diagnostics',
                      icon: Icon(
                        LucideIcons.activity,
                        color: showDebugOverlay
                            ? AppTheme.primary
                            : AppTheme.textSecondary,
                      ),
                      onPressed: onToggleDebug,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                Row(
                  children: [
                    AppSegmentSwitch<bool>(
                      selected: review.useDeepInk,
                      options: const [
                        (value: false, label: 'Deep Color'),
                        (value: true, label: 'Deep Ink'),
                      ],
                      onChanged: isBusy ? (_) {} : onChangeEnhanceMode,
                    ),
                    const Spacer(),
                    Text(
                      '${review.frame.processingMs}ms',
                      style: AppTheme.tabular(
                        Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Cropped warped sheet canvas
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(AppSpace.xs),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppTheme.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SheetAnswerOverlayView(
                    image: review.croppedImage!,
                    template: review.template,
                    answerByQ: review.answerByQ,
                    keyByQ: review.keyByQ,
                    flaggedQuestions: review.flaggedQuestions,
                    multipleQuestions: review.multipleQuestions,
                    refinedCentersByQuestion:
                        review.frame.refinedCentersByQuestion,
                    hasAnswerKey: review.hasAnswerKey,
                    cleanRingsOnly: true,
                    showMissedKey: false,
                    onQuestionTapped: onTapQuestion,
                  ),
                  if (showDebugOverlay)
                    Positioned(
                      left: AppSpace.xs,
                      top: AppSpace.xs,
                      right: AppSpace.xs,
                      child: _DebugInfoCard(result: review.frame),
                    ),
                  if (isBusy)
                    Container(
                      color: Colors.white70,
                      child: const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Quick interactive jump bar for flagged & wrong questions
          if (issues.isNotEmpty)
            Container(
              height: 38,
              color: AppTheme.surface,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                itemCount: issues.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final item = issues[idx];
                  final fg = item.isFlag ? AppTheme.warning : AppTheme.danger;
                  final bg =
                      item.isFlag ? AppTheme.warningSoft : AppTheme.dangerSoft;
                  return InkWell(
                    onTap: () => onTapQuestion(item.q),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: fg.withValues(alpha: 0.25)),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Q${item.q}',
                        style: AppTheme.tabular(
                          TextStyle(
                            color: fg,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

          // Structured review footer
          Container(
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              border: Border(top: BorderSide(color: AppTheme.border)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 14,
                  offset: Offset(0, -4),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(
              AppSpace.md,
              AppSpace.sm,
              AppSpace.md,
              AppSpace.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        review.hasAnswerKey
                            ? '${review.correctCount} / ${exam.questionCount} correct'
                            : '${review.correctCount} / ${exam.questionCount} marked',
                        style: AppTheme.tabular(
                          Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    InkWell(
                      onTap: onAssignStudent,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: review.savedScanId != null
                              ? AppTheme.surfaceMuted
                              : AppTheme.warningSoft,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: review.savedScanId != null
                                ? AppTheme.border
                                : AppTheme.warning.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              review.savedScanId != null
                                  ? LucideIcons.user
                                  : LucideIcons.userPlus,
                              size: 15,
                              color: review.savedScanId != null
                                  ? AppTheme.textSecondary
                                  : AppTheme.warning,
                            ),
                            const SizedBox(width: 6),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 155),
                              child: Text(
                                review.studentLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.tabular(
                                  TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: review.savedScanId != null
                                        ? AppTheme.textPrimary
                                        : AppTheme.warning,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                Wrap(
                  spacing: AppSpace.md,
                  runSpacing: 4,
                  children: [
                    _LegendItem(
                      color: _green,
                      label: review.hasAnswerKey
                          ? 'Correct ${review.correctCount}'
                          : 'Marked ${review.correctCount}',
                    ),
                    if (review.hasAnswerKey)
                      _LegendItem(
                        color: _red,
                        label: 'Wrong ${review.wrongCount}',
                      ),
                    _LegendItem(
                      color: _yellow,
                      label: 'Check ${review.flaggedCount}',
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      shape: const StadiumBorder(),
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: isBusy ? null : onNext,
                    child: Text(nextButtonText),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: AppTheme.tabular(
            const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickRowFixSheet extends StatelessWidget {
  const _QuickRowFixSheet({
    required this.exam,
    required this.review,
    required this.question,
    required this.currentOptions,
    required this.wasFlagged,
    required this.onSelectOptions,
  });

  final Exam exam;
  final _CapturedSheetReview review;
  final dynamic question;
  final List<int> currentOptions;
  final bool wasFlagged;
  final void Function(List<int> options, String status) onSelectOptions;

  @override
  Widget build(BuildContext context) {
    final labels = SheetLayout.optionLabels.take(exam.optionCount).toList();
    final qNum = question.questionNumber as int;
    final key = review.keyByQ[qNum];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.md,
          0,
          AppSpace.md,
          AppSpace.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: AppSpace.xs,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Question $qNum',
                        style: AppTheme.tabular(
                          Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      if (wasFlagged)
                        const AppStatusTag(
                          label: 'Check',
                          foreground: AppTheme.warning,
                          background: AppTheme.warningSoft,
                        ),
                    ],
                  ),
                ),
                if (key != null) ...[
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    key.cancelled
                        ? 'Key: Cancelled'
                        : 'Key: ${key.opts.map((i) => SheetLayout.optionLabels[i]).join(',')}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            if (review.croppedImage != null)
              Container(
                height: 76,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppTheme.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: CustomPaint(
                  painter: _ZoomedRowPainter(
                    image: review.croppedImage!,
                    template: review.template,
                    questionNumber: qNum,
                    refinedCentersByQuestion:
                        review.frame.refinedCentersByQuestion,
                  ),
                ),
              ),
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.xs,
              runSpacing: AppSpace.xs,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < labels.length; i++)
                  _QuickOptionButton(
                    label: labels[i],
                    selected:
                        currentOptions.length == 1 && currentOptions.first == i,
                    onPressed: () => onSelectOptions([i], 'marked'),
                  ),
                _QuickOptionButton(
                  label: 'Blank',
                  selected: currentOptions.isEmpty && !wasFlagged,
                  onPressed: () => onSelectOptions(const [], 'blank'),
                ),
                _QuickOptionButton(
                  label: 'Multiple',
                  selected: currentOptions.length > 1,
                  onPressed: () {
                    final nextMulti = currentOptions.length >= 2
                        ? currentOptions
                        : const [0, 1];
                    onSelectOptions(nextMulti, 'multiple');
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickOptionButton extends StatelessWidget {
  const _QuickOptionButton({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (selected) {
      return FilledButton(
        onPressed: onPressed,
        child: Text(label),
      );
    }
    return OutlinedButton(
      onPressed: onPressed,
      child: Text(label),
    );
  }
}

class _ZoomedRowPainter extends CustomPainter {
  const _ZoomedRowPainter({
    required this.image,
    required this.template,
    required this.questionNumber,
    this.refinedCentersByQuestion = const {},
  });

  final ui.Image image;
  final SheetTemplate template;
  final int questionNumber;
  final Map<int, List<Point2D>> refinedCentersByQuestion;

  @override
  void paint(Canvas canvas, Size size) {
    final tq = template.questionByNumber(questionNumber);
    if (tq == null || tq.centers.isEmpty) return;

    final resolved = SheetAnswerOverlayView.resolveRowImageCenters(
      qNum: questionNumber,
      image: image,
      template: template,
      refinedCentersByQuestion: refinedCentersByQuestion,
    );

    final double cropLeft;
    final double cropRight;
    final double cropTop;
    final double cropBottom;

    if (resolved != null && resolved.isNotEmpty) {
      cropLeft = (resolved.first.x - 32.0).clamp(0.0, image.width - 10.0);
      cropRight =
          (resolved.last.x + 20.0).clamp(cropLeft + 10, image.width.toDouble());
      final cy = resolved.first.y;
      cropTop = (cy - 18.0).clamp(0.0, image.height - 10.0);
      cropBottom =
          (cy + 18.0).clamp(cropTop + 10, image.height.toDouble());
    } else {
      final sx = image.width / template.canonicalWidth;
      final sy = image.height / template.canonicalHeight;

      cropLeft = ((tq.labelLeftX - 8.0) * sx).clamp(0.0, image.width - 10.0);
      cropRight = ((tq.centers.last.x + tq.radius + 10.0) * sx)
          .clamp(cropLeft + 10, image.width.toDouble());
      final cy = tq.centers.first.y * sy;
      final padY = tq.radius * sy * 1.9;
      cropTop = (cy - padY).clamp(0.0, image.height - 10.0);
      cropBottom = (cy + padY).clamp(cropTop + 10, image.height.toDouble());
    }

    final src = Rect.fromLTRB(cropLeft, cropTop, cropRight, cropBottom);
    final scaleX = size.width / src.width;
    final scaleY = size.height / src.height;
    final scale = math.min(scaleX, scaleY);
    final dstW = src.width * scale;
    final dstH = src.height * scale;
    final dst = Rect.fromLTWH(
      (size.width - dstW) / 2,
      (size.height - dstH) / 2,
      dstW,
      dstH,
    );
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  @override
  bool shouldRepaint(covariant _ZoomedRowPainter old) =>
      old.questionNumber != questionNumber || old.image != image;
}

LivePreviewDetection _toEngineLiveDetection(OmrLiveFrameResult live) {
  return LivePreviewDetection(
    pageFound: live.pageFound,
    quadNormalized: live.quadNormalized
        .map((p) => Point2D(p.x, p.y))
        .toList(growable: false),
    areaRatio: live.areaRatio,
    sharpnessVariance: live.sharpnessVariance,
    isQualityAcceptable: live.isQualityAcceptable,
    guidance: live.guidance,
  );
}

class _PageOutlinePainter extends CustomPainter {
  const _PageOutlinePainter({
    required this.quadNormalized,
    required this.isReady,
    required this.progress,
  });

  final List<LayoutPoint> quadNormalized;
  final bool isReady;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final bracketPaint = Paint()
      ..color = isReady ? const Color(0xFF4ADE80) : Colors.white54
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final l = size.width * 0.08;
    final t = size.height * 0.06;
    final r = size.width - l;
    final b = size.height - t;
    const arm = 24.0;

    // Clean optical corner L-brackets instead of a heavy full rectangle
    canvas.drawLine(Offset(l, t), Offset(l + arm, t), bracketPaint);
    canvas.drawLine(Offset(l, t), Offset(l, t + arm), bracketPaint);
    canvas.drawLine(Offset(r, t), Offset(r - arm, t), bracketPaint);
    canvas.drawLine(Offset(r, t), Offset(r, t + arm), bracketPaint);
    canvas.drawLine(Offset(l, b), Offset(l + arm, b), bracketPaint);
    canvas.drawLine(Offset(l, b), Offset(l, b - arm), bracketPaint);
    canvas.drawLine(Offset(r, b), Offset(r - arm, b), bracketPaint);
    canvas.drawLine(Offset(r, b), Offset(r, b - arm), bracketPaint);

    if (quadNormalized.length == 4) {
      final strokeColor =
          isReady ? const Color(0xFF4ADE80) : const Color(0xFFFBBF24);
      final fillPaint = Paint()
        ..color = strokeColor.withValues(alpha: 0.10)
        ..style = PaintingStyle.fill;
      final outlinePaint = Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4;

      final path = Path();
      for (var i = 0; i < 4; i++) {
        final pt = Offset(
          quadNormalized[i].x * size.width,
          quadNormalized[i].y * size.height,
        );
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, fillPaint);
      canvas.drawPath(path, outlinePaint);

      for (var i = 0; i < 4; i++) {
        final pt = Offset(
          quadNormalized[i].x * size.width,
          quadNormalized[i].y * size.height,
        );
        canvas.drawCircle(pt, 4.5, Paint()..color = strokeColor);
      }

      if (isReady && progress > 0.01) {
        var cx = 0.0;
        var cy = 0.0;
        for (final pt in quadNormalized) {
          cx += pt.x * size.width;
          cy += pt.y * size.height;
        }
        final center = Offset(cx * 0.25, cy * 0.25);
        canvas.drawCircle(
          center,
          22,
          Paint()
            ..color = Colors.black45
            ..style = PaintingStyle.fill,
        );
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: 18),
          -math.pi / 2,
          progress.clamp(0.0, 1.0) * 2 * math.pi,
          false,
          Paint()
            ..color = const Color(0xFF4ADE80)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.2
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PageOutlinePainter oldDelegate) =>
      quadNormalized != oldDelegate.quadNormalized ||
      isReady != oldDelegate.isReady ||
      progress != oldDelegate.progress;
}

class _DebugInfoCard extends StatelessWidget {
  const _DebugInfoCard({this.result, this.live});
  final OmrFrameResult? result;
  final OmrLiveFrameResult? live;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: const Color(0xEB111827),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (live != null)
            Text(
              'Live: ${live!.pageFound ? "Locked" : "Searching"} | '
              'Area ${(live!.areaRatio * 100).toStringAsFixed(0)}% | '
              'Sharp ${live!.sharpnessVariance.toStringAsFixed(0)} | '
              '${live!.elapsedMs}ms',
              style: AppTheme.tabular(
                const TextStyle(color: Color(0xFF93C5FD), fontSize: 11.5),
              ),
            ),
          if (result != null) ...[
            Text(
              'Scan (${result!.status.name}): '
              'Area ${(result!.sheetAreaRatio * 100).toStringAsFixed(0)}% | '
              'Rot ${result!.rotDeg}° | '
              'Blur ${result!.blurVariance.toStringAsFixed(0)} | '
              'Quality ${(result!.sheetQuality * 100).toStringAsFixed(0)}% | '
              '${result!.processingMs}ms',
              style: AppTheme.tabular(
                const TextStyle(color: Color(0xFF86EFAC), fontSize: 11.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StudentPickerDialog extends StatefulWidget {
  const _StudentPickerDialog({
    required this.students,
    this.scannedStudentIds = const {},
  });
  final List<Student> students;
  final Set<int> scannedStudentIds;

  @override
  State<_StudentPickerDialog> createState() => _StudentPickerDialogState();
}

class _StudentPickerDialogState extends State<_StudentPickerDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.students.where((s) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return s.pin.toLowerCase().contains(q) ||
          s.name.toLowerCase().contains(q);
    }).toList()
      ..sort((a, b) {
        final sa = widget.scannedStudentIds.contains(a.id) ? 1 : 0;
        final sb = widget.scannedStudentIds.contains(b.id) ? 1 : 0;
        if (sa != sb) return sa.compareTo(sb);
        return a.pin.compareTo(b.pin);
      });

    return AppDialog(
      title: 'Assign sheet to student',
      maxWidth: 420,
      content: SizedBox(
        height: 360,
        child: Column(
          children: [
            TextField(
              autofocus: false,
              decoration: const InputDecoration(
                hintText: 'Search PIN or name',
                prefixIcon: Icon(LucideIcons.search, size: 18),
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            const SizedBox(height: AppSpace.sm),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        'No matching students',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final st = filtered[i];
                        final alreadyScanned =
                            widget.scannedStudentIds.contains(st.id);
                        return ListTile(
                          dense: true,
                          title: Text(
                            '${st.pin} • ${st.name}',
                            style: AppTheme.tabular(
                              const TextStyle(
                                fontWeight: FontWeight.w500,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          subtitle: Text(
                            'Y${st.year} ${st.branch} ${st.classSection}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          trailing: alreadyScanned
                              ? const AppStatusTag(
                                  label: 'Scanned',
                                  foreground: AppTheme.emerald,
                                  background: AppTheme.emeraldSoft,
                                )
                              : null,
                          onTap: () => Navigator.of(context).pop(st),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
