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
import 'package:permission_handler/permission_handler.dart';
import 'package:vibration/vibration.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/scoring/exam_scorer.dart';
import '../../../core/widgets/common_states.dart';
import '../../../omr/live_capture_tracker.dart'
    show LiveCaptureStabilityTracker, LivePreviewDetection;
import '../../../omr/template/sheet_template.dart'
    show Point2D, SheetTemplate;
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

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  CameraController? _cameraController;
  bool _cameraReady = false;
  String? _cameraError;
  bool _torchOn = false;
  bool _isProcessingFrame = false;
  bool _isCapturingPhoto = false;
  bool _isProcessingImport = false;
  bool _pausedForDialog = false;
  bool _showDebugOverlay = false;

  final LiveCaptureStabilityTracker _stability = LiveCaptureStabilityTracker(
    requiredHoldMs: 600,
  );
  AudioPlayer? _audioPlayer;

  OmrLiveFrameResult? _liveResult;
  double _stableProgress = 0.0;
  OmrFrameResult? _latestFrame;
  String _guidance = 'Point camera at OMR sheet';
  int _sessionScannedCount = 0;

  /// Active full-screen cropped sheet review. While non-null, camera capture
  /// stays paused until the user explicitly taps the "Next" button.
  _CapturedSheetReview? _activeReview;
  ui.Image? _retiredReviewImage;

  /// Queued gallery photo bytes for batch upload review (1 sheet at a time).
  List<Uint8List> _galleryQueueBytes = const [];
  int _galleryIndex = 0;

  bool get _isReviewing => _activeReview != null;
  bool get _isBusy => _isCapturingPhoto || _isProcessingImport;

  @override
  void initState() {
    super.initState();
    _initCameraAndWorker();
  }

  @override
  void dispose() {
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
              : 'Live camera streaming runs on Android/iOS. Use "Upload Photo" below to scan OMR sheet photos.';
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
        ResolutionPreset.veryHigh,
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
    final uBytes = hasYuvPlanes ? Uint8List.fromList(image.planes[1].bytes) : null;
    final vBytes = hasYuvPlanes ? Uint8List.fromList(image.planes[2].bytes) : null;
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
        _stableProgress = update.stableProgress;
        _guidance = update.statusMessage;
      });

      if (update.shouldCapture) {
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
          _guidance = 'Taking full-resolution photo...';
          _stableProgress = 0.0;
        });
      }
      await _stopLiveStream();
      try {
        await ctrl.setFocusMode(FocusMode.auto);
        await Future<void>.delayed(const Duration(milliseconds: 60));
      } catch (_) {}

      final xfile = await ctrl.takePicture();
      final photoBytes = await xfile.readAsBytes();
      _stability.markCaptured(
        DateTime.now().millisecondsSinceEpoch,
        capturedQuad,
      );

      if (!mounted) return;
      setState(() => _guidance = 'Cropping & scoring sheet...');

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
      if (selectedBytes.isEmpty) {
        return;
      }

      _galleryQueueBytes = selectedBytes;
      _galleryIndex = 0;
      await _processGalleryItemAt(exam, 0);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gallery upload failed: $e')),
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
            'Cropping & scoring photo ${index + 1}/${_galleryQueueBytes.length}...';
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
          height: res.warpedHeight > 0 ? res.warpedHeight : template.warpedHeight,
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
        final replace = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('Sheet Already Scanned'),
            content: Text(
              '${matchedEs!.snapshotName.isEmpty ? matchedEs.code : matchedEs.snapshotName} '
              '(Page $page) was already scanned. Replace it or preview without overwriting?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Keep Old Scan'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Replace & Save'),
              ),
            ],
          ),
        );
        _pausedForDialog = false;
        shouldSave = replace == true;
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
        studentLabel = '$studentLabel (Preview only)';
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

  Future<void> _toggleEnhanceView() async {
    final review = _activeReview;
    if (review == null) return;
    final deepInk = review.frame.deepInkPngBytes;
    final deepColor = review.warpedPngBytes;
    if (deepInk == null || deepColor == null) return;
    final nextInk = !review.useDeepInk;
    final nextImg = await _decodeUiImage(nextInk ? deepInk : deepColor);
    if (!mounted) {
      nextImg.dispose();
      return;
    }
    _setActiveReview(
      review.copyWith(croppedImage: nextImg, useDeepInk: nextInk),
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
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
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
          builder: (ctx) => AlertDialog(
            title: const Text('Select Sheet Page'),
            content: const Text('Which page is this uploaded sheet?'),
            actions: [
              TextButton(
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
      // Persist any row edits the user already made before assigning student.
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
    final hasMoreGallery =
        _galleryQueueBytes.isNotEmpty && _galleryIndex + 1 < _galleryQueueBytes.length;
    if (review?.fromGallery == true && hasMoreGallery) {
      _setActiveReview(null, guidance: 'Skipped sheet');
      _galleryIndex++;
      await _processGalleryItemAt(exam, _galleryIndex);
      return;
    }

    _galleryQueueBytes = const [];
    _galleryIndex = 0;
    _setActiveReview(null, guidance: 'Ready — point camera at sheet');
    await _startLiveStreamIfReady();
  }

  Future<void> _advanceNext(Exam exam) async {
    final review = _activeReview;
    if (review != null && !review.isRejected && review.savedScanId == null) {
      _pausedForDialog = true;
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Student Not Assigned'),
          content: const Text(
            'This sheet has not been assigned to a student yet. Assign now before moving to the next sheet?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('skip'),
              child: const Text('Skip Without Saving'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('assign'),
              child: const Text('Assign Student'),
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
    required Map<String, Map<int, ({Set<int> opts, bool cancelled})>> keysBySet,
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
    final students =
        await ref.read(studentRepositoryProvider).getAllStudents();
    if (!mounted) return null;
    return showDialog<Student>(
      context: context,
      builder: (ctx) => _StudentPickerDialog(students: students),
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
              icon: Icons.qr_code_scanner,
              title: 'Exam not found',
              subtitle: 'Unable to open scanner.',
            ),
          );
        }

        final totalScanned = scansAsync.value?.length ?? _sessionScannedCount;
        final review = _activeReview;

        if (review != null) {
          return Scaffold(
            backgroundColor: Colors.white,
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
              onToggleDeepInk: review.frame.deepInkPngBytes != null
                  ? _toggleEnhanceView
                  : null,
              onAssignStudent: () => _assignStudentForReview(exam),
              onSelectSet: (s) => _changeReviewSet(exam, s),
              onTapQuestion: (q) => _openQuickRowFixSheet(exam, q),
              onRetake: () => _discardOrRetake(exam),
              onNext: () => _advanceNext(exam),
            ),
          );
        }

        return Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(exam.name),
            actions: [
              IconButton(
                tooltip: 'Debug Overlay',
                icon: Icon(
                  _showDebugOverlay
                      ? Icons.bug_report
                      : Icons.bug_report_outlined,
                ),
                onPressed: () =>
                    setState(() => _showDebugOverlay = !_showDebugOverlay),
              ),
              if (_cameraReady)
                IconButton(
                  tooltip: 'Torch',
                  icon: Icon(_torchOn ? Icons.flash_on : Icons.flash_off),
                  onPressed: _toggleTorch,
                ),
              IconButton(
                tooltip: 'Review Flagged',
                icon: const Icon(Icons.fact_check_outlined),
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
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color:
              isReadyLive ? Colors.green.shade800 : Colors.blueGrey.shade900,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _guidance,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              if (_stableProgress > 0.0 && _stableProgress < 1.0) ...[
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: _stableProgress,
                  minHeight: 4,
                  backgroundColor: Colors.white24,
                  color: Colors.greenAccent,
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
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _cameraError ?? 'Initializing camera...',
                      style: const TextStyle(color: Colors.white70),
                      textAlign: TextAlign.center,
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
                        CircularProgressIndicator(color: Colors.white),
                        SizedBox(height: 12),
                        Text(
                          'Cropping & grading sheet...',
                          style: TextStyle(color: Colors.white, fontSize: 15),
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
        Container(
          color: Colors.grey.shade900,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Chip(
                      label: Text('Scanned: $totalScanned'),
                      avatar: const Icon(Icons.check_circle, size: 18),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Capture or upload a sheet photo',
                        style: TextStyle(color: Colors.white70),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (_cameraReady) ...[
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: _isBusy
                              ? null
                              : () => _captureAndScanFullRes(exam),
                          icon: const Icon(Icons.camera_alt),
                          label: const Text('Capture'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed:
                            _isBusy ? null : () => _importFromGallery(exam),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Upload Photo'),
                      ),
                    ),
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
    this.onToggleDeepInk,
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
  final VoidCallback? onToggleDeepInk;
  final VoidCallback onAssignStudent;
  final void Function(String setLabel) onSelectSet;
  final ValueChanged<int> onTapQuestion;
  final VoidCallback onRetake;
  final VoidCallback onNext;

  static const Color _green = Color(0xFF16A34A);
  static const Color _red = Color(0xFFDC2626);
  static const Color _yellow = Color(0xFFEAB308);
  static const Color _primaryBlue = Color(0xFF1A73E8);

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
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sheetTitle,
                          style: const TextStyle(
                            color: Color(0xFF111827),
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Could not align OMR sheet — please retake clearly',
                          style: TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Debug Details',
                    icon: const Icon(Icons.bug_report_outlined,
                        color: Color(0xFF475569)),
                    onPressed: onToggleDebug,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            size: 64, color: Color(0xFFDC2626)),
                        const SizedBox(height: 12),
                        Text(
                          review.rejectMessage ?? 'Alignment check failed',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF111827),
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (showDebugOverlay) ...[
                          const SizedBox(height: 16),
                          _DebugInfoCard(result: review.frame),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: SizedBox(
                height: 50,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: isBusy ? null : onRetake,
                  child: Text(
                    hasNextGallery ? 'Skip / Next  ->' : 'Retake Photo',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final subtitleText = review.flaggedCount > 0
        ? 'Pinch to zoom · tap a yellow row to fix it'
        : 'Pinch to zoom · tap any row to edit';

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Clean White Top Header matching user style ("Sheet 1 of 1" + subtitle)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sheetTitle,
                        style: const TextStyle(
                          color: Color(0xFF111827),
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitleText,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (exam.setCount > 0)
                  PopupMenuButton<String>(
                    onSelected: onSelectSet,
                    itemBuilder: (_) => SheetLayout.setLabels
                        .take(exam.setCount)
                        .map(
                          (s) => PopupMenuItem(value: s, child: Text('Set $s')),
                        )
                        .toList(),
                    child: Container(
                      margin: const EdgeInsets.only(top: 4, right: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Text(
                        'Set ${review.setName}',
                        style: const TextStyle(
                          color: Color(0xFF1D4ED8),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                if (onToggleDeepInk != null)
                  IconButton(
                    tooltip: review.useDeepInk
                        ? 'Switch to Deep Color'
                        : 'Switch to Deep Ink (Low Vision)',
                    icon: Icon(
                      review.useDeepInk
                          ? Icons.contrast
                          : Icons.contrast_outlined,
                      color: review.useDeepInk
                          ? _primaryBlue
                          : const Color(0xFF475569),
                    ),
                    onPressed: isBusy ? null : onToggleDeepInk,
                  ),
                IconButton(
                  tooltip: review.savedScanId != null
                      ? 'Undo / Retake'
                      : 'Retake',
                  icon: const Icon(Icons.refresh, color: Color(0xFF475569)),
                  onPressed: isBusy ? null : onRetake,
                ),
                IconButton(
                  tooltip: 'Debug Info',
                  icon: Icon(
                    showDebugOverlay
                        ? Icons.bug_report
                        : Icons.bug_report_outlined,
                    color: const Color(0xFF475569),
                  ),
                  onPressed: onToggleDebug,
                ),
              ],
            ),
          ),

          // Main clean cropped warped sheet filling the center viewport
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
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
                      left: 10,
                      top: 10,
                      right: 10,
                      child: _DebugInfoCard(result: review.frame),
                    ),
                  if (isBusy)
                    Container(
                      color: Colors.white70,
                      child: const Center(
                        child: CircularProgressIndicator(),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Clean White Footer: Score headline + 3-color legend + vivid blue Next ->
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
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
                        style: const TextStyle(
                          color: Color(0xFF111827),
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: onAssignStudent,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: review.savedScanId != null
                              ? const Color(0xFFF1F5F9)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: review.savedScanId != null
                                ? const Color(0xFFCBD5E1)
                                : const Color(0xFFF59E0B),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              review.savedScanId != null
                                  ? Icons.person_outline
                                  : Icons.person_add_alt_1,
                              size: 14,
                              color: review.savedScanId != null
                                  ? const Color(0xFF334155)
                                  : const Color(0xFFB45309),
                            ),
                            const SizedBox(width: 4),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 150),
                              child: Text(
                                review.studentLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: review.savedScanId != null
                                      ? const Color(0xFF334155)
                                      : const Color(0xFF92400E),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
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
                const SizedBox(height: 12),
                SizedBox(
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _primaryBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: isBusy ? null : onNext,
                    child: Text(
                      nextButtonText,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF334155),
            fontSize: 14,
            fontWeight: FontWeight.w500,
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
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Question $qNum',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF111827),
                        ),
                      ),
                      if (wasFlagged)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Check',
                            style: TextStyle(
                              color: Color(0xFF92400E),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (key != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    key.cancelled
                        ? 'Key: Cancelled'
                        : 'Key: ${key.opts.map((i) => SheetLayout.optionLabels[i]).join(',')}',
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            if (review.croppedImage != null)
              Container(
                height: 76,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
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
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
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
        child: Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      );
    }
    return OutlinedButton(
      onPressed: onPressed,
      child: Text(
        label,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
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

      cropLeft =
          ((tq.labelLeftX - 8.0) * sx).clamp(0.0, image.width - 10.0);
      cropRight = ((tq.centers.last.x + tq.radius + 10.0) * sx)
          .clamp(cropLeft + 10, image.width.toDouble());
      final cy = tq.centers.first.y * sy;
      final padY = tq.radius * sy * 1.9;
      cropTop = (cy - padY).clamp(0.0, image.height - 10.0);
      cropBottom =
          (cy + padY).clamp(cropTop + 10, image.height.toDouble());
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
    final guidePaint = Paint()
      ..color = (isReady ? Colors.greenAccent : Colors.white38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final marginX = size.width * 0.08;
    final marginY = size.height * 0.06;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          marginX,
          marginY,
          size.width - marginX,
          size.height - marginY,
        ),
        const Radius.circular(12),
      ),
      guidePaint,
    );

    if (quadNormalized.length == 4) {
      final strokeColor = isReady
          ? (progress > 0 ? Colors.greenAccent : Colors.lightGreenAccent)
          : Colors.amberAccent;
      final fillPaint = Paint()
        ..color = strokeColor.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill;
      final outlinePaint = Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;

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
        canvas.drawCircle(pt, 6.0, Paint()..color = strokeColor);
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
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.black87,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (live != null)
            Text(
              'Live Y-plane: ${live!.pageFound ? "Found" : "Searching"} | '
              'Area: ${(live!.areaRatio * 100).toStringAsFixed(1)}% | '
              'Sharp: ${live!.sharpnessVariance.toStringAsFixed(1)} | '
              '${live!.elapsedMs}ms',
              style: const TextStyle(color: Colors.cyanAccent, fontSize: 11.5),
            ),
          if (result != null) ...[
            Text(
              'Full Scan (${result!.status.name}): '
              'Area ${(result!.sheetAreaRatio * 100).toStringAsFixed(1)}% | '
              'Bubble ${result!.sourceBubblePx.toStringAsFixed(1)}px | '
              'LineErr ${result!.maxRuleLineOffsetPx.toStringAsFixed(2)}px | '
              'Blur ${result!.blurVariance.toStringAsFixed(1)} | '
              'Quality ${(result!.sheetQuality * 100).toStringAsFixed(0)}% | '
              '${result!.processingMs}ms',
              style: const TextStyle(
                color: Colors.lightGreenAccent,
                fontSize: 11.5,
              ),
            ),
            if (result!.codePayload != null)
              Text(
                'Code: ${result!.codePayload!.encode()}',
                style: const TextStyle(color: Colors.white, fontSize: 11.5),
              ),
            if (result!.questions.isNotEmpty)
              Text(
                'Q1-Q5: ${result!.questions.take(5).map((q) => "Q${q.questionNumber}:${q.detectedOptions.map((o) => SheetLayout.optionLabels[o]).join('+')}(${q.omrStatus.name})").join('  ')}',
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
          ],
        ],
      ),
    );
  }
}

class _StudentPickerDialog extends StatefulWidget {
  const _StudentPickerDialog({required this.students});
  final List<Student> students;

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
    }).toList();

    return AlertDialog(
      title: const Text('Assign Sheet to Student'),
      content: SizedBox(
        width: 400,
        height: 400,
        child: Column(
          children: [
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search PIN or name',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('No matching students'))
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final st = filtered[i];
                        return ListTile(
                          title: Text('${st.pin} • ${st.name}'),
                          subtitle: Text(
                              'Y${st.year} ${st.branch} ${st.classSection}'),
                          onTap: () => Navigator.of(context).pop(st),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
