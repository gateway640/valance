import 'dart:async';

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

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/widgets/common_states.dart';
import '../../../omr/align/page_detector.dart'
    show LiveCaptureStabilityTracker, LivePreviewDetection;
import '../../../omr/template/sheet_template.dart' show Point2D;
import '../../exams/presentation/exams_controller.dart';
import '../../students/presentation/students_controller.dart';
import '../domain/omr_frame_processor.dart';
import '../domain/scan_pipeline_models.dart';
import 'scanner_controller.dart';

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key, required this.examId});

  final int examId;

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  CameraController? _cameraController;
  bool _cameraReady = false;
  String? _cameraError;
  bool _torchOn = false;
  bool _isProcessingFrame = false;
  bool _isCapturingPhoto = false;
  bool _pausedForDialog = false;
  bool _showDebugOverlay = false;

  final LiveCaptureStabilityTracker _stability = LiveCaptureStabilityTracker(
    requiredHoldMs: 600,
  );
  final AudioPlayer _audioPlayer = AudioPlayer();

  OmrLiveFrameResult? _liveResult;
  double _stableProgress = 0.0;
  OmrFrameResult? _latestFrame;
  String _guidance = 'Point camera at OMR sheet';
  int _sessionScannedCount = 0;
  int? _lastSavedScanId;
  String? _lastStudentSummary;

  @override
  void initState() {
    super.initState();
    _initCameraAndWorker();
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    _audioPlayer.dispose();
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
              ? 'Live OpenCV scanner runs on Android / iOS native builds.'
              : 'Live camera streaming runs on Android/iOS. Use "Import Photo" below to scan saved OMR photos on desktop.';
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

      if (ctrl.supportsImageStreaming()) {
        await ctrl.startImageStream(_onCameraFrame);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cameraError = 'Camera init error: $e');
      }
    }
  }

  void _onCameraFrame(CameraImage image) {
    if (_isProcessingFrame ||
        _isCapturingPhoto ||
        _pausedForDialog ||
        !mounted) {
      return;
    }
    final exam = ref.read(examStreamProvider(widget.examId)).value;
    if (exam == null) return;

    _isProcessingFrame = true;
    final plane = image.planes.first;
    final isBgra = image.planes.length == 1 && plane.bytesPerPixel == 4;
    final bytesCopy = Uint8List.fromList(plane.bytes);
    final sensorOri = _cameraController?.description.sensorOrientation ?? 90;

    final input = OmrCameraFrameInput(
      bytes: bytesCopy,
      width: image.width,
      height: image.height,
      rowStride: plane.bytesPerRow,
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
      if (!mounted || _pausedForDialog || _isCapturingPhoto) return;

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
    if (ctrl == null || !_cameraReady || _isCapturingPhoto || _pausedForDialog) {
      return;
    }

    _isCapturingPhoto = true;
    final capturedQuad = _liveResult?.quadNormalized
        .map((p) => Point2D(p.x, p.y))
        .toList(growable: false);

    try {
      if (mounted) {
        setState(() => _guidance = 'Taking full-resolution photo...');
      }
      if (ctrl.value.isStreamingImages) {
        await ctrl.stopImageStream();
      }
      final xfile = await ctrl.takePicture();
      final photoBytes = await xfile.readAsBytes();
      _stability.markCaptured(
        DateTime.now().millisecondsSinceEpoch,
        capturedQuad,
      );

      if (!mounted) return;
      setState(() => _guidance = 'Aligning & scoring sheet...');

      final layout = _layoutForExam(exam);
      final processor = ref.read(scannerControllerProvider.notifier).processor;
      final res = await processor.processEncodedImage(
        photoBytes,
        layout: layout,
        expectedExamCode: exam.code,
        encodeWarpedPng: true,
      );
      if (!mounted) return;

      setState(() {
        _latestFrame = res;
        _stableProgress = 0.0;
        _guidance = res.instruction;
      });

      if (res.status == ScanPipelineStatus.ready) {
        await _handleAcceptedSheet(
          exam,
          res,
          originalPhotoBytes: photoBytes,
        );
      } else if (res.status == ScanPipelineStatus.codeNotFound &&
          res.warpedGrayBytes != null) {
        await _handleCodeFailedFallback(
          exam,
          res,
          originalPhotoBytes: photoBytes,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.instruction)),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _guidance = 'Capture failed: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Capture failed: $e')),
        );
      }
    } finally {
      _isCapturingPhoto = false;
      if (mounted &&
          _cameraController != null &&
          _cameraController!.value.isInitialized &&
          _cameraController!.supportsImageStreaming() &&
          !_cameraController!.value.isStreamingImages) {
        try {
          await _cameraController!.startImageStream(_onCameraFrame);
        } catch (_) {}
      }
    }
  }

  Future<void> _importFromGallery(Exam exam) async {
    setState(() => _pausedForDialog = true);
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();

      final layout = _layoutForExam(exam);
      final processor = ref.read(scannerControllerProvider.notifier).processor;
      final res = await processor.processEncodedImage(
        bytes,
        layout: layout,
        expectedExamCode: exam.code,
        encodeWarpedPng: true,
      );
      if (!mounted) return;
      setState(() {
        _latestFrame = res;
        _guidance = res.instruction;
      });

      if (res.status == ScanPipelineStatus.ready) {
        await _handleAcceptedSheet(
          exam,
          res,
          originalPhotoBytes: bytes,
        );
      } else if (res.status == ScanPipelineStatus.codeNotFound &&
          res.warpedGrayBytes != null) {
        await _handleCodeFailedFallback(
          exam,
          res,
          originalPhotoBytes: bytes,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.instruction)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gallery scan failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _pausedForDialog = false);
    }
  }

  Future<void> _handleAcceptedSheet(
    Exam exam,
    OmrFrameResult res, {
    Uint8List? originalPhotoBytes,
  }) async {
    _pausedForDialog = true;
    try {
      final controller = ref.read(scannerControllerProvider.notifier);
      final payload = res.codePayload!;
      final matchedEs = await controller.findExamStudentByCode(
        examId: exam.id,
        studentCode: payload.studentCode,
      );

      bool replaceExisting = true;
      if (matchedEs != null) {
        final existing = await controller.findExistingScan(
          examId: exam.id,
          examStudentId: matchedEs.id,
          page: payload.page,
        );
        if (existing != null && mounted) {
          final decision = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: const Text('Sheet Already Scanned'),
              content: Text(
                '${matchedEs.snapshotName.isEmpty ? payload.studentCode : matchedEs.snapshotName} '
                '(Page ${payload.page}) was already scanned. Replace it or keep the previous scan?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Keep Existing'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: const Text('Replace'),
                ),
              ],
            ),
          );
          if (decision != true) {
            setState(() => _guidance = 'Kept previous scan. Show next sheet.');
            return;
          }
          replaceExisting = true;
        }
      }

      final pngBytes = res.warpedPngBytes ??
          await controller.processor.encodeGrayToPng(
            res.warpedGrayBytes!,
            width: res.warpedWidth > 0 ? res.warpedWidth : 2080,
            height: res.warpedHeight > 0 ? res.warpedHeight : 2930,
          );

      final saveRes = await controller.saveScannedSheet(
        exam: exam,
        frameResult: res,
        pngBytes: pngBytes,
        originalPhotoBytes: originalPhotoBytes,
        explicitExamStudentId: matchedEs?.id,
        explicitPage: payload.page,
        replaceExisting: replaceExisting,
      );

      await _playSuccessFeedback();
      if (!mounted) return;

      var label = matchedEs != null && matchedEs.snapshotName.isNotEmpty
          ? '${matchedEs.snapshotPin} · ${matchedEs.snapshotName}'
          : 'Spare (${payload.studentCode})';

      if (matchedEs == null ||
          (matchedEs.isSpare && matchedEs.studentId == null)) {
        final pickedStudent = await _pickStudentDialog();
        if (pickedStudent != null) {
          await controller.assignScanToStudent(
            exam: exam,
            scanId: saveRes.scanId,
            student: pickedStudent,
          );
          label = '${pickedStudent.pin} · ${pickedStudent.name}';
        }
      }

      if (!mounted) return;
      final pageInfo = exam.questionCount > AppConstants.maxQuestionsPerPage
          ? ' (Page ${payload.page}/2)'
          : '';
      final flagInfo = saveRes.status == 'flagged'
          ? ' • Flagged for review'
          : (saveRes.status == 'incomplete' ? ' • Scan Page 2' : '');

      setState(() {
        _sessionScannedCount++;
        _lastSavedScanId = saveRes.scanId;
        _lastStudentSummary = '$label$pageInfo$flagInfo';
        _guidance = 'Saved $label$pageInfo';
      });
    } finally {
      _pausedForDialog = false;
    }
  }

  Future<void> _handleCodeFailedFallback(
    Exam exam,
    OmrFrameResult res, {
    Uint8List? originalPhotoBytes,
  }) async {
    _pausedForDialog = true;
    try {
      final choice = await _pickStudentAndPageDialog(exam);
      if (choice == null || !mounted) return;

      final controller = ref.read(scannerControllerProvider.notifier);
      final pngBytes = res.warpedPngBytes ??
          await controller.processor.encodeGrayToPng(
            res.warpedGrayBytes!,
            width: res.warpedWidth > 0 ? res.warpedWidth : 2080,
            height: res.warpedHeight > 0 ? res.warpedHeight : 2930,
          );

      final saveRes = await controller.saveScannedSheet(
        exam: exam,
        frameResult: res,
        pngBytes: pngBytes,
        originalPhotoBytes: originalPhotoBytes,
        explicitPage: choice.page,
        replaceExisting: true,
      );
      await controller.assignScanToStudent(
        exam: exam,
        scanId: saveRes.scanId,
        student: choice.student,
      );
      await _playSuccessFeedback();
      if (!mounted) return;
      setState(() {
        _sessionScannedCount++;
        _lastSavedScanId = saveRes.scanId;
        _lastStudentSummary =
            '${choice.student.pin} · ${choice.student.name} (Manual P${choice.page})';
        _guidance = 'Saved manually for ${choice.student.name}';
      });
    } finally {
      _pausedForDialog = false;
    }
  }

  Future<Student?> _pickStudentDialog() async {
    final students = ref.read(studentsStreamProvider).value ?? const <Student>[];
    return showDialog<Student>(
      context: context,
      builder: (ctx) => _StudentPickerDialog(students: students),
    );
  }

  Future<({Student student, int page})?> _pickStudentAndPageDialog(
    Exam exam,
  ) async {
    final student = await _pickStudentDialog();
    if (student == null || !mounted) return null;
    var page = 1;
    if (exam.questionCount > AppConstants.maxQuestionsPerPage) {
      final p = await showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Select Sheet Page'),
          content: const Text('Barcode could not be read. Which page is this?'),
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
      if (p == null) return null;
      page = p;
    }
    return (student: student, page: page);
  }

  Future<void> _playSuccessFeedback() async {
    try {
      await _audioPlayer.play(AssetSource('sounds/beep.wav'));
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

  Future<void> _undoLast(Exam exam) async {
    final scanId = _lastSavedScanId;
    if (scanId == null) return;
    await ref.read(scannerControllerProvider.notifier).undoScan(exam, scanId);
    _stability.reset();
    if (!mounted) return;
    setState(() {
      _lastSavedScanId = null;
      _lastStudentSummary = null;
      _sessionScannedCount = (_sessionScannedCount - 1).clamp(0, 999999);
      _guidance = 'Last scan undone. Ready to scan.';
    });
  }

  static SheetLayout _layoutForExam(Exam exam) => SheetLayout(
        questionCount: exam.questionCount,
        optionCount: exam.optionCount,
        setCount: exam.setCount,
        codeType: SheetCodeType.fromDb(exam.codeType),
        includePhoto: exam.includePhoto,
        version: exam.layoutVersion,
      );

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
        final liveQuad = _liveResult?.quadNormalized ?? const <LayoutPoint>[];
        final isReadyLive =
            (_liveResult?.pageFound ?? false) && (_liveResult?.isQualityAcceptable ?? false);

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
          body: Column(
            children: [
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                color: isReadyLive || _latestFrame?.status == ScanPipelineStatus.ready
                    ? Colors.green.shade800
                    : Colors.blueGrey.shade900,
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
                      CameraPreview(_cameraController!)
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
                    CustomPaint(
                      painter: _PageOutlinePainter(
                        quadNormalized: liveQuad.isNotEmpty
                            ? liveQuad
                            : (_latestFrame?.detectedQuadNormalized ?? const []),
                        isReady: isReadyLive ||
                            _latestFrame?.status == ScanPipelineStatus.ready,
                        progress: _stableProgress,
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
                          Expanded(
                            child: Text(
                              _lastStudentSummary ?? 'Ready for next sheet',
                              style: const TextStyle(color: Colors.white),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (_lastSavedScanId != null)
                            TextButton.icon(
                              onPressed: () => _undoLast(exam),
                              icon: const Icon(Icons.undo, color: Colors.amber),
                              label: const Text(
                                'Undo',
                                style: TextStyle(color: Colors.amber),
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
                                onPressed: _isCapturingPhoto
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
                              onPressed: _isCapturingPhoto
                                  ? null
                                  : () => _importFromGallery(exam),
                              icon: const Icon(Icons.photo_library_outlined),
                              label: const Text('Import Photo'),
                            ),
                          ),
                          if (_latestFrame != null &&
                              _latestFrame!.warpedGrayBytes != null) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                onPressed: () => _handleCodeFailedFallback(
                                  exam,
                                  _latestFrame!,
                                ),
                                icon: const Icon(Icons.person_search),
                                label: const Text('Pick Student'),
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
          ),
        );
      },
    );
  }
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
                          subtitle:
                              Text('Y${st.year} ${st.branch} ${st.classSection}'),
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
