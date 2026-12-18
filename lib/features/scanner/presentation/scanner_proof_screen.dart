import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:printing/printing.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../sheets/domain/sheet_pdf_generator.dart';
import '../domain/scan_pipeline_models.dart';
import 'scanner_controller.dart';

/// Proof screen: generate a sample OMR PDF and run the full Stages 1–9
/// OpenCV + pure-Dart pipeline with diagnostics & overlay inspection.
class ScannerProofScreen extends ConsumerStatefulWidget {
  const ScannerProofScreen({super.key});

  @override
  ConsumerState<ScannerProofScreen> createState() => _ScannerProofScreenState();
}

class _ScannerProofScreenState extends ConsumerState<ScannerProofScreen> {
  int _questionCount = 160;
  int _optionCount = 4;
  final int _setCount = 0;
  SheetCodeType _codeType = SheetCodeType.qr;
  bool _busy = false;
  OmrFrameResult? _result;
  String? _error;

  Future<void> _exportSamplePdf() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final fonts = await ref.read(pdfFontBundleProvider.future);
      final layout = SheetLayout(
        questionCount: _questionCount,
        optionCount: _optionCount,
        setCount: _setCount,
        codeType: _codeType,
      );
      final pdfBytes = await SheetPdfGenerator.generatePdf(
        layout: layout,
        exam: SheetExamRenderData(
          examCode: 'PR00F1',
          examName: 'OMR Pipeline Proof',
          examType: 'Calibration',
          subject: 'CV Verification',
          examDate: DateTime.now(),
          maxMarksHundredths: _questionCount * 100,
          collegeName: AppConstants.collegeName,
          collegeAddress: AppConstants.collegeLocation,
        ),
        students: const [
          SheetStudentRenderData(
            studentCode: 'ST0001',
            isSpare: false,
            pin: '23CS0145',
            name: 'Ravi Kumar',
            year: '3',
            branch: 'CSE',
            classSection: 'A',
          ),
        ],
        fonts: fonts,
      );
      await Printing.sharePdf(
        bytes: pdfBytes,
        filename: 'valance_omr_proof_sheet.pdf',
      );
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _testPhotoScan({required bool fromRasterSample}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      Uint8List imageBytes;
      final layout = SheetLayout(
        questionCount: _questionCount,
        optionCount: _optionCount,
        setCount: _setCount,
        codeType: _codeType,
      );

      if (fromRasterSample) {
        final fonts = await ref.read(pdfFontBundleProvider.future);
        final pdfBytes = await SheetPdfGenerator.generatePdf(
          layout: layout,
          exam: SheetExamRenderData(
            examCode: 'PR00F1',
            examName: 'OMR Pipeline Proof',
            examType: 'Calibration',
            subject: 'CV Verification',
            examDate: DateTime.now(),
            maxMarksHundredths: _questionCount * 100,
            collegeName: AppConstants.collegeName,
            collegeAddress: AppConstants.collegeLocation,
          ),
          students: const [
            SheetStudentRenderData(
              studentCode: 'ST0001',
              isSpare: false,
              pin: '23CS0145',
              name: 'Ravi Kumar',
              year: '3',
              branch: 'CSE',
              classSection: 'A',
            ),
          ],
          fonts: fonts,
          runInIsolate: true,
        );
        Uint8List? png;
        await for (final r in Printing.raster(pdfBytes, pages: [0], dpi: 200)) {
          png = await r.toPng();
          break;
        }
        if (png == null) throw StateError('Failed to rasterize PDF');
        imageBytes = _paintSampleMarksOnRaster(png, layout);
      } else {
        final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
        if (picked == null) {
          setState(() => _busy = false);
          return;
        }
        imageBytes = await picked.readAsBytes();
      }

      final processor = ref.read(scannerControllerProvider.notifier).processor;
      final res = await processor.processEncodedImage(
        imageBytes,
        layout: layout,
        encodeWarpedPng: true,
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _busy = false;
      });
    }
  }

  /// Paints dark filled sample bubbles on Q1..Q_N (plus a multi-mark and a
  /// blank) onto the rasterized PDF so the self-test exercises Stage 7–9.
  Uint8List _paintSampleMarksOnRaster(Uint8List pngBytes, SheetLayout layout) {
    final mat = cv.imdecode(pngBytes, cv.IMREAD_COLOR);
    if (mat.isEmpty) return pngBytes;
    try {
      final sx = mat.cols / SheetLayout.pageWidthMm;
      final sy = mat.rows / SheetLayout.pageHeightMm;
      final rows = layout.questionsForPage(1);
      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        if (i == 4) continue; // leave Q5 blank
        final optIdx = i % row.bubbles.length;
        final b = row.bubbles[optIdx];
        final r = (b.radiusMm * ((sx + sy) * 0.5) * 0.92).round();
        cv.circle(
          mat,
          cv.Point((b.centerMm.x * sx).round(), (b.centerMm.y * sy).round()),
          r,
          cv.Scalar(45, 45, 45),
          thickness: -1,
        );
        if (i == 9 && row.bubbles.length > 1) {
          final b2 = row.bubbles[(optIdx + 1) % row.bubbles.length];
          cv.circle(
            mat,
            cv.Point((b2.centerMm.x * sx).round(), (b2.centerMm.y * sy).round()),
            r,
            cv.Scalar(45, 45, 45),
            thickness: -1,
          );
        }
      }
      final (ok, encoded) = cv.imencode('.png', mat);
      return ok ? encoded : pngBytes;
    } finally {
      mat.dispose();
    }
  }

  static const _questionPresets = <({String label, int questions})>[
    (label: 'EAPCET (160)', questions: 160),
    (label: '50 Q', questions: 50),
    (label: '60 Q', questions: 60),
    (label: 'JEE Advanced (54)', questions: 54),
    (label: 'JEE Main (75)', questions: 75),
    (label: '90 Q', questions: 90),
    (label: '100 Q', questions: 100),
    (label: '120 Q', questions: 120),
    (label: '150 Q', questions: 150),
    (label: 'NEET (180)', questions: 180),
    (label: '200 Q', questions: 200),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final previewPng =
        _result?.alignedOverlayPngBytes ?? _result?.warpedPngBytes;

    return Scaffold(
      appBar: AppBar(title: const Text('Sheet & Scanner Proof')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Test Configuration',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _questionPresets.map((preset) {
                      return ChoiceChip(
                        label: Text(preset.label),
                        selected: _questionCount == preset.questions,
                        onSelected: (_) =>
                            setState(() => _questionCount = preset.questions),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: Text('Questions: $_questionCount')),
                      DropdownButton<int>(
                        value: _questionCount,
                        items: [
                          10,
                          25,
                          50,
                          54,
                          60,
                          75,
                          90,
                          100,
                          120,
                          150,
                          160,
                          180,
                          200
                        ]
                            .map((q) =>
                                DropdownMenuItem(value: q, child: Text('$q')))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _questionCount = v);
                        },
                      ),
                      const SizedBox(width: 16),
                      Expanded(child: Text('Options: $_optionCount')),
                      DropdownButton<int>(
                        value: _optionCount,
                        items: [2, 3, 4, 5]
                            .map((o) =>
                                DropdownMenuItem(value: o, child: Text('$o')))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _optionCount = v);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<SheetCodeType>(
                    segments: const [
                      ButtonSegment(
                          value: SheetCodeType.qr, label: Text('QR Code')),
                      ButtonSegment(
                          value: SheetCodeType.code128, label: Text('Code 128')),
                    ],
                    selected: {_codeType},
                    onSelectionChanged: (s) =>
                        setState(() => _codeType = s.first),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : _exportSamplePdf,
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('Export Sample PDF'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _busy
                            ? null
                            : () => _testPhotoScan(fromRasterSample: false),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Scan Printed Photo'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _testPhotoScan(fromRasterSample: true),
                        icon: const Icon(Icons.auto_awesome_outlined),
                        label: const Text('Self-Test Sample Sheet'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: LinearProgressIndicator(),
            ),
          if (_error != null)
            Card(
              color: cs.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child:
                    Text(_error!, style: TextStyle(color: cs.onErrorContainer)),
              ),
            ),
          if (_result != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Result: ${_result!.instruction}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Status: ${_result!.status.name} | '
                      'Area: ${(_result!.sheetAreaRatio * 100).toStringAsFixed(1)}% | '
                      'LineErr: ${_result!.maxRuleLineOffsetPx.toStringAsFixed(2)} px | '
                      'BlurVar: ${_result!.blurVariance.toStringAsFixed(1)} | '
                      'Quality (μ1-μ0): ${(_result!.sheetQuality * 100).toStringAsFixed(0)}% | '
                      'Time: ${_result!.processingMs} ms',
                    ),
                    Text(
                      '2-Means Thresholds: μ0=${(_result!.mu0 * 100).toStringAsFixed(1)}%  '
                      'μ1=${(_result!.mu1 * 100).toStringAsFixed(1)}%  '
                      'emptyT=${(_result!.emptyThreshold * 100).toStringAsFixed(1)}%  '
                      'filledT=${(_result!.filledThreshold * 100).toStringAsFixed(1)}%',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (_result!.codePayload != null)
                      Text('Decoded Code: ${_result!.codePayload!.encode()}'),
                    if (previewPng != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Aligned ${_result!.warpedWidth}×${_result!.warpedHeight} Overlay:',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 360,
                        decoration: BoxDecoration(
                          border: Border.all(color: cs.outlineVariant),
                        ),
                        child: Image.memory(
                          previewPng,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ],
                    if (_result!.questions.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Bubble Disc Coverages (0%=empty, 100%=filled):',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      ..._result!.questions.take(25).map((q) {
                        final scoresStr = q.fillScores
                            .asMap()
                            .entries
                            .map((e) =>
                                '${SheetLayout.optionLabels[e.key]}:${(e.value * 100).toStringAsFixed(0)}%')
                            .join('  ');
                        final ansStr = q.detectedOptions.isEmpty
                            ? 'Blank'
                            : q.detectedOptions
                                .map((o) => SheetLayout.optionLabels[o])
                                .join('+');
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            'Q${q.questionNumber.toString().padLeft(2, "0")}: [$ansStr] (${q.omrStatus.name}) — $scoresStr',
                            style: TextStyle(
                              fontSize: 12,
                              color: q.flag == AnswerFlag.none
                                  ? null
                                  : cs.error,
                            ),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
