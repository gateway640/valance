import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../exams/presentation/exams_controller.dart';
import 'sheets_controller.dart';

class SheetPreviewScreen extends ConsumerStatefulWidget {
  const SheetPreviewScreen({super.key, required this.examId});

  final int examId;

  @override
  ConsumerState<SheetPreviewScreen> createState() => _SheetPreviewScreenState();
}

class _SheetPreviewScreenState extends ConsumerState<SheetPreviewScreen> {
  int _spareCount = 5;
  bool _splitBySection = false;
  Uint8List? _firstPagePreviewPng;
  bool _loadingPreview = false;
  String? _previewError;
  int? _previewKey;

  Future<void> _loadFirstPagePreview(Exam exam) async {
    if (_loadingPreview) return;
    setState(() {
      _loadingPreview = true;
      _previewError = null;
    });
    try {
      final pdfBytes = await ref
          .read(sheetsControllerProvider.notifier)
          .generateSinglePreviewPdf(exam: exam, spareCount: _spareCount);
      Uint8List? png;
      await for (final raster in Printing.raster(pdfBytes, pages: [0], dpi: 150)) {
        png = await raster.toPng();
        break;
      }
      if (!mounted) return;
      setState(() {
        _firstPagePreviewPng = png;
        _previewKey = exam.id;
        _loadingPreview = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _previewError = e.toString();
        _loadingPreview = false;
      });
    }
  }

  Future<void> _exportAndAction(
    Exam exam, {
    required String action,
  }) async {
    try {
      final controller = ref.read(sheetsControllerProvider.notifier);

      if (_splitBySection && action != 'print') {
        final groups = await controller.generateSplitBatchPdfs(
          exam: exam,
          spareCount: _spareCount,
        );
        if (groups.isEmpty || !mounted) return;
        final archive = Archive();
        for (final entry in groups.entries) {
          archive.addFile(
            ArchiveFile(
              '${exam.code}_${entry.key}.pdf',
              entry.value.length,
              entry.value,
            ),
          );
        }
        final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive)!);
        final fileName = '${exam.name.replaceAll(' ', '_')}_sections.zip';
        await FilePicker.saveFile(
          fileName: fileName,
          bytes: zipBytes,
          mimeType: 'application/zip',
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved ${groups.length} section PDFs in ZIP.')),
        );
        return;
      }

      final pdfBytes = await controller.generateFullBatchPdf(
        exam: exam,
        spareCount: _spareCount,
      );
      if (pdfBytes.isEmpty || !mounted) return;

      final safeName =
          '${exam.name.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_')}_OMR.pdf';
      if (action == 'print') {
        await Printing.layoutPdf(
          name: safeName,
          format: PdfPageFormat.a4,
          onLayout: (_) async => pdfBytes,
        );
      } else if (action == 'share') {
        await Printing.sharePdf(bytes: pdfBytes, filename: safeName);
      } else {
        final savedUri = await FilePicker.saveFile(
          fileName: safeName,
          bytes: pdfBytes,
          mimeType: 'application/pdf',
        );
        if (savedUri != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('OMR sheet PDF saved.')),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF export failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final examAsync = ref.watch(examStreamProvider(widget.examId));
    final examStudentsAsync =
        ref.watch(examStudentsStreamProvider(widget.examId));
    final progress = ref.watch(sheetsControllerProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('OMR sheets & PDF')),
      body: ResponsiveBody(
        child: AsyncBody<Exam?>(
        value: examAsync,
        builder: (exam) {
          if (exam == null) {
            return const EmptyStateView(
              icon: Icons.picture_as_pdf_outlined,
              title: 'Exam not found',
              subtitle: 'Unable to load sheet preview.',
            );
          }

          if (_previewKey != exam.id && !_loadingPreview && _previewError == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _loadFirstPagePreview(exam);
            });
          }

          final allEs = examStudentsAsync.value ?? const <ExamStudent>[];
          final assigned =
              allEs.where((s) => !s.isSpare || s.studentId != null).toList();
          final pagesPerSheet =
              exam.questionCount > AppConstants.maxQuestionsPerPage ? 2 : 1;
          final totalPages = (assigned.length + _spareCount) * pagesPerSheet;
          final missingPhotoCount = exam.includePhoto
              ? assigned.where((s) => s.snapshotPhotoPath == null).length
              : 0;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Print scale reminder + missing photo warning
              Card(
                color: cs.secondaryContainer,
                child: const ListTile(
                  leading: Icon(Icons.print_outlined),
                  title: Text(
                    'Print at 100% scale (Actual Size)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'Avoid "Fit to Page" if possible so sheet borders and bubbles stay crisp. Slight printer scaling is tolerated.',
                  ),
                ),
              ),
              if (missingPhotoCount > 0) ...[
                const SizedBox(height: 8),
                Card(
                  color: cs.tertiaryContainer,
                  child: ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: Text(
                      '$missingPhotoCount student(s) have no photo',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text(
                      'Empty photo boxes will be printed cleanly without blocking export.',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // Controls Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Batch Summary: $totalPages pages total',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${assigned.length} students + $_spareCount spare sheets × $pagesPerSheet page(s) each',
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Spare Sheets',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          IconButton.outlined(
                            onPressed: progress.isGenerating || _spareCount == 0
                                ? null
                                : () => setState(() => _spareCount--),
                            icon: const Icon(Icons.remove),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Text(
                              '$_spareCount',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          IconButton.outlined(
                            onPressed: progress.isGenerating || _spareCount >= 50
                                ? null
                                : () => setState(() => _spareCount++),
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Split export by branch / section'),
                        subtitle: const Text(
                          'Packages separate PDFs per class inside a ZIP archive.',
                        ),
                        value: _splitBySection,
                        onChanged: progress.isGenerating
                            ? null
                            : (v) => setState(() => _splitBySection = v),
                      ),
                      if (progress.isGenerating) ...[
                        const SizedBox(height: 10),
                        LinearProgressIndicator(value: progress.fraction),
                        const SizedBox(height: 6),
                        Text(
                          'Generating sheets in background: ${progress.completed} / ${progress.total}',
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: progress.isGenerating
                                ? null
                                : () => _exportAndAction(exam, action: 'save'),
                            icon: const Icon(Icons.save_alt),
                            label: Text(
                              _splitBySection ? 'Save Section ZIP' : 'Save PDF',
                            ),
                          ),
                          if (!_splitBySection)
                            FilledButton.tonalIcon(
                              onPressed: progress.isGenerating
                                  ? null
                                  : () =>
                                      _exportAndAction(exam, action: 'share'),
                              icon: const Icon(Icons.share_outlined),
                              label: const Text('Share'),
                            ),
                          if (!_splitBySection)
                            OutlinedButton.icon(
                              onPressed: progress.isGenerating
                                  ? null
                                  : () =>
                                      _exportAndAction(exam, action: 'print'),
                              icon: const Icon(Icons.print),
                              label: const Text('Print'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // First page preview
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'First Page Preview',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    tooltip: 'Refresh Preview',
                    icon: const Icon(Icons.refresh),
                    onPressed: _loadingPreview
                        ? null
                        : () => _loadFirstPagePreview(exam),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: cs.outlineVariant),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: _loadingPreview
                    ? const Padding(
                        padding: EdgeInsets.all(48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : _previewError != null
                        ? ErrorStateView(
                            message: _previewError!,
                            onRetry: () => _loadFirstPagePreview(exam),
                          )
                        : _firstPagePreviewPng == null
                            ? const Padding(
                                padding: EdgeInsets.all(48),
                                child: Center(child: Text('No preview')),
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  _firstPagePreviewPng!,
                                  fit: BoxFit.contain,
                                ),
                              ),
              ),
            ],
          );
        },
        ),
      ),
    );
  }
}
