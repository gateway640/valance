import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../sheets/domain/sheet_pdf_generator.dart';
import '../domain/scan_pipeline_models.dart';
import 'scanner_controller.dart';

/// Proof screen: generate a sample OMR PDF and inspect the pure-Dart OMR
/// detection, perspective alignment, and overlay scoring pipeline.
class ScannerProofScreen extends ConsumerStatefulWidget {
  const ScannerProofScreen({super.key});

  @override
  ConsumerState<ScannerProofScreen> createState() => _ScannerProofScreenState();
}

class _ScannerProofScreenState extends ConsumerState<ScannerProofScreen> {
  final int _questionCount = 160;
  final int _optionCount = 4;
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
  /// blank) onto the rasterized PDF using pure-Dart `image` package.
  Uint8List _paintSampleMarksOnRaster(Uint8List pngBytes, SheetLayout layout) {
    final decoded = img.decodePng(pngBytes);
    if (decoded == null) return pngBytes;
    final sx = decoded.width / SheetLayout.pageWidthMm;
    final sy = decoded.height / SheetLayout.pageHeightMm;
    final rows = layout.questionsForPage(1);
    final fillColor = img.ColorRgba8(45, 45, 45, 255);
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (i == 4) continue; // leave Q5 blank
      final optIdx = i % row.bubbles.length;
      final b = row.bubbles[optIdx];
      final r = (b.radiusMm * ((sx + sy) * 0.5) * 0.92).round();
      img.fillCircle(
        decoded,
        x: (b.centerMm.x * sx).round(),
        y: (b.centerMm.y * sy).round(),
        radius: r,
        color: fillColor,
      );
      if (i == 9 && row.bubbles.length > 1) {
        final b2 = row.bubbles[(optIdx + 1) % row.bubbles.length];
        img.fillCircle(
          decoded,
          x: (b2.centerMm.x * sx).round(),
          y: (b2.centerMm.y * sy).round(),
          radius: r,
          color: fillColor,
        );
      }
    }
    return Uint8List.fromList(img.encodePng(decoded));
  }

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
          Container(
            decoration: AppTheme.cardDecoration(radius: AppRadius.md),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'EAMCET calibration test',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      const AppStatusTag(
                        label: '160Q · A–D',
                        foreground: AppTheme.primary,
                        background: AppTheme.primarySoft,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  AppSelectField<SheetCodeType>(
                    label: 'Sheet code format',
                    value: _codeType,
                    compact: true,
                    options: const [
                      AppSelectOption(value: SheetCodeType.qr, label: 'QR Code'),
                      AppSelectOption(value: SheetCodeType.code128, label: 'Code 128'),
                    ],
                    onChanged: (v) => setState(() => _codeType = v),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : _exportSamplePdf,
                        icon: const Icon(LucideIcons.fileText, size: 17),
                        label: const Text('Export Sample PDF'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _busy
                            ? null
                            : () => _testPhotoScan(fromRasterSample: false),
                        icon: const Icon(LucideIcons.images, size: 17),
                        label: const Text('Scan Printed Photo'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _testPhotoScan(fromRasterSample: true),
                        icon: const Icon(LucideIcons.sparkles, size: 17),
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
