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
import '../../exams/presentation/exams_controller.dart';
import '../../students/presentation/students_controller.dart';
import '../domain/consensus_tracker.dart';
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
  bool _pausedForDialog = false;
  bool _showDebugOverlay = false;

  final ConsensusTracker _consensus = ConsensusTracker();
  final AudioPlayer _audioPlayer = AudioPlayer();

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
              ? 'Live OpenCV scanner runs on Android / desktop native builds.'
              : 'Live camera streaming is active on Android/iOS. Use "Import Photo" below to scan sheets on desktop.';
        });
      }
      return;
    }

    try {
      final perm = await Permission.camera.request();
      if (!perm.isGranted) {
        if (mounted) {
          setState(() => _cameraError = 'Camera permission is required to scan sheets.');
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
    if (_isProcessingFrame || _pausedForDialog || !mounted) return;
    final exam = ref.read(examStreamProvider(widget.examId)).value;
    if (exam == null) return;

    _isProcessingFrame = true;
    final plane = image.planes.first;
    final isBgra = image.planes.length == 1 &&
        plane.bytesPerPixel == 4;
    final bytesCopy = Uint8List.fromList(plane.bytes);
    final sensorOri =
        _cameraController?.description.sensorOrientation ?? 90;

    final input = OmrCameraFrameInput(
      bytes: bytesCopy,
      width: image.width,
      height: image.height,
      rowStride: plane.bytesPerRow,
      sensorOrientationDegrees: sensorOri,
      isBgra: isBgra,
    );

    _processFrame(exam, input);
  }

  Future<void> _processFrame(Exam exam, OmrCameraFrameInput input) async {
    try {
      final layout = SheetLayout(
        questionCount: exam.questionCount,
        optionCount: exam.optionCount,
        setCount: exam.setCount,
        codeType: SheetCodeType.fromDb(exam.codeType),
        includePhoto: exam.includePhoto,
        version: exam.layoutVersion,
      );
      final processor = ref.read(scannerControllerProvider.notifier).processor;
      final res = await processor.processCameraFrame(
        input,
        layout: layout,
        expectedExamCode: exam.code,
        encodeWarpedPng: false,
      );
      if (!mounted) return;

      if (res.status == ScanPipelineStatus.ready) {
        final decision = _consensus.addFrame(res);
        setState(() {
          _latestFrame = res;
          if (decision.state == ConsensusState.ignoredAlreadyScanned) {
            _guidance = 'Already scanned — show next sheet';
          } else if (decision.state == ConsensusState.collecting) {
            _guidance =
                'Hold steady (${decision.framesCollected}/${decision.requiredFrames})';
          }
        });

        if (decision.state == ConsensusState.accepted ||
            decision.state == ConsensusState.acceptedWithDisagreementFlags) {
          final merged = decision.mergedResult!;
          await _handleAcceptedSheet(exam, merged);
        }
      } else {
        if (res.status != ScanPipelineStatus.codeNotFound) {
          _consensus.clearBuffer();
        }
        setState(() {
          _latestFrame = res;
          _guidance = res.instruction;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _guidance = 'Frame error: $e');
      }
    } finally {
      _isProcessingFrame = false;
    }
  }

  Future<void> _importFromGallery(Exam exam) async {
    setState(() => _pausedForDialog = true);
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();

      final layout = SheetLayout(
        questionCount: exam.questionCount,
        optionCount: exam.optionCount,
        setCount: exam.setCount,
        codeType: SheetCodeType.fromDb(exam.codeType),
        includePhoto: exam.includePhoto,
        version: exam.layoutVersion,
      );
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
        await _handleAcceptedSheet(exam, res);
      } else if (res.status == ScanPipelineStatus.codeNotFound &&
          res.warpedGrayBytes != null) {
        await _handleCodeFailedFallback(exam, res);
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

  Future<void> _handleAcceptedSheet(Exam exam, OmrFrameResult res) async {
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
          await controller.processor.encodeGrayToPng(res.warpedGrayBytes!);

      final saveRes = await controller.saveScannedSheet(
        exam: exam,
        frameResult: res,
        pngBytes: pngBytes,
        explicitExamStudentId: matchedEs?.id,
        explicitPage: payload.page,
        replaceExisting: replaceExisting,
      );

      await _playSuccessFeedback();
      if (!mounted) return;

      // Spare sheet or unmapped code -> ask teacher to pick the student manually.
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

  Future<void> _handleCodeFailedFallback(Exam exam, OmrFrameResult res) async {
    final choice = await _pickStudentAndPageDialog(exam);
    if (choice == null || !mounted) return;

    final controller = ref.read(scannerControllerProvider.notifier);
    final pngBytes = res.warpedPngBytes ??
        await controller.processor.encodeGrayToPng(res.warpedGrayBytes!);

    final saveRes = await controller.saveScannedSheet(
      exam: exam,
      frameResult: res,
      pngBytes: pngBytes,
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
    _consensus.clearLock();
    if (!mounted) return;
    setState(() {
      _lastSavedScanId = null;
      _lastStudentSummary = null;
      _sessionScannedCount = (_sessionScannedCount - 1).clamp(0, 999999);
      _guidance = 'Last scan undone. Ready to scan.';
    });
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
                  _showDebugOverlay ? Icons.bug_report : Icons.bug_report_outlined,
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
              // Top Guidance Banner
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                color: _latestFrame?.status == ScanPipelineStatus.ready
                    ? Colors.green.shade800
                    : Colors.blueGrey.shade900,
                child: Text(
                  _guidance,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),

              // Camera Viewport + Live Marker Overlay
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
                    if (_latestFrame != null)
                      CustomPaint(
                        painter: _MarkerOverlayPainter(
                          markers: _latestFrame!.detectedMarkers,
                          allFound: _latestFrame!.hasAllMarkers,
                        ),
                      ),
                    if (_showDebugOverlay && _latestFrame != null)
                      Positioned(
                        left: 12,
                        top: 12,
                        right: 12,
                        child: _DebugInfoCard(result: _latestFrame!),
                      ),
                  ],
                ),
              ),

              // Bottom Status & Controls Bar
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
                          Expanded(
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              onPressed: () => _importFromGallery(exam),
                              icon: const Icon(Icons.photo_library_outlined),
                              label: const Text('Import Photo'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (_latestFrame != null &&
                              _latestFrame!.warpedGrayBytes != null)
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

class _MarkerOverlayPainter extends CustomPainter {
  const _MarkerOverlayPainter({
    required this.markers,
    required this.allFound,
  });

  final List<DetectedMarkerOverlay> markers;
  final bool allFound;

  @override
  void paint(Canvas canvas, Size size) {
    final guidePaint = Paint()
      ..color = (allFound ? Colors.greenAccent : Colors.white38)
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

    final markerPaint = Paint()
      ..color = allFound ? Colors.greenAccent : Colors.amberAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;

    for (final m in markers) {
      if (m.cornersNormalized.length != 4) continue;
      final path = Path();
      for (var i = 0; i < 4; i++) {
        final pt = Offset(
          m.cornersNormalized[i].x * size.width,
          m.cornersNormalized[i].y * size.height,
        );
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, markerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _MarkerOverlayPainter oldDelegate) =>
      markers != oldDelegate.markers || allFound != oldDelegate.allFound;
}

class _DebugInfoCard extends StatelessWidget {
  const _DebugInfoCard({required this.result});
  final OmrFrameResult result;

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
          Text(
            'Markers: ${result.detectedMarkers.length}/4 | '
            'Area: ${(result.sheetAreaRatio * 100).toStringAsFixed(1)}% | '
            'BlurVar: ${result.blurVariance.toStringAsFixed(1)} | '
            'Glare: ${(result.glareRatio * 100).toStringAsFixed(1)}% | '
            '${result.processingMs}ms',
            style: const TextStyle(color: Colors.lightGreenAccent, fontSize: 11.5),
          ),
          if (result.codePayload != null)
            Text(
              'Code: ${result.codePayload!.encode()}',
              style: const TextStyle(color: Colors.white, fontSize: 11.5),
            ),
          if (result.questions.isNotEmpty)
            Text(
              'Sample Q1-Q5: ${result.questions.take(5).map((q) => "Q${q.questionNumber}:${q.detectedOptions.map((o) => SheetLayout.optionLabels[o]).join('+')}(${q.flag.dbValue})").join('  ')}',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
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
