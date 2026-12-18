import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/utils/media_store.dart';
import '../../../core/widgets/common_states.dart';
import '../../../omr/template/sheet_template.dart';
import '../../exams/presentation/exams_controller.dart';
import '../../students/presentation/students_controller.dart';
import '../data/scan_repository.dart';
import 'scanner_controller.dart';

class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key, required this.examId});

  final int examId;

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  bool _showAllScans = false;
  final Map<String, ui.Image> _imageCache = {};

  @override
  void dispose() {
    for (final img in _imageCache.values) {
      img.dispose();
    }
    _imageCache.clear();
    super.dispose();
  }

  Future<ui.Image?> _loadWarpedImage(String path) async {
    if (_imageCache.containsKey(path)) return _imageCache[path];
    final bytes = await MediaStore.readBytes(path);
    if (bytes == null || bytes.isEmpty) return null;
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    _imageCache[path] = frame.image;
    return frame.image;
  }

  Future<void> _assignStudent(Exam exam, FlaggedScanDetail detail) async {
    final students = ref.read(studentsStreamProvider).value ?? const <Student>[];
    final picked = await showDialog<Student>(
      context: context,
      builder: (ctx) => _QuickStudentSearchDialog(students: students),
    );
    if (picked == null) return;
    await ref.read(scannerControllerProvider.notifier).assignScanToStudent(
          exam: exam,
          scanId: detail.scan.id,
          student: picked,
        );
  }

  @override
  Widget build(BuildContext context) {
    final examAsync = ref.watch(examStreamProvider(widget.examId));
    final queueAsync = ref.watch(reviewQueueStreamProvider(widget.examId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Review Flagged Sheets'),
        actions: [
          FilterChip(
            label: Text(_showAllScans ? 'Showing All' : 'Flagged Only'),
            selected: _showAllScans,
            onSelected: (v) => setState(() => _showAllScans = v),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: AsyncBody<Exam?>(
        value: examAsync,
        builder: (exam) {
          if (exam == null) {
            return const EmptyStateView(
              icon: Icons.fact_check_outlined,
              title: 'Exam not found',
              subtitle: 'Unable to load review queue.',
            );
          }

          return AsyncBody<List<FlaggedScanDetail>>(
            value: queueAsync,
            builder: (allScans) {
              if (allScans.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.document_scanner_outlined,
                  title: 'No sheets scanned yet',
                  subtitle: 'Scan sheets first to inspect or review answers.',
                );
              }

              final filtered = _showAllScans
                  ? allScans
                  : allScans
                      .where(
                        (d) =>
                            d.scan.status != 'ok' ||
                            d.scan.examStudentId == null ||
                            d.answers.any((a) => a.flag != 'none'),
                      )
                      .toList();

              if (filtered.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.verified_outlined,
                  title: 'All clear — zero flags!',
                  subtitle:
                      'Every scanned sheet is clean and ready for result approval.',
                );
              }

              final layout = SheetLayout(
                questionCount: exam.questionCount,
                optionCount: exam.optionCount,
                setCount: exam.setCount,
                codeType: SheetCodeType.fromDb(exam.codeType),
                includePhoto: exam.includePhoto,
                version: exam.layoutVersion,
              );
              final template = SheetTemplate.fromSheetLayout(layout, scale: 2.5);

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: filtered.length,
                itemBuilder: (context, idx) {
                  final detail = filtered[idx];
                  return _ReviewScanCard(
                    exam: exam,
                    template: template,
                    detail: detail,
                    showAllQuestions: _showAllScans,
                    loadWarpedImage: _loadWarpedImage,
                    onAssignStudent: () => _assignStudent(exam, detail),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _ReviewScanCard extends ConsumerWidget {
  const _ReviewScanCard({
    required this.exam,
    required this.template,
    required this.detail,
    required this.showAllQuestions,
    required this.loadWarpedImage,
    required this.onAssignStudent,
  });

  final Exam exam;
  final SheetTemplate template;
  final FlaggedScanDetail detail;
  final bool showAllQuestions;
  final Future<ui.Image?> Function(String path) loadWarpedImage;
  final VoidCallback onAssignStudent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final es = detail.examStudent;
    final title = es == null || es.snapshotName.isEmpty
        ? 'Unassigned Sheet (${es?.code ?? "Manual"})'
        : '${es.snapshotPin} • ${es.snapshotName}';

    final needsSet = exam.setCount > 0 &&
        (detail.scan.setLabel == null || detail.scan.setLabel!.isEmpty);

    final questionsToShow = showAllQuestions
        ? detail.answers
        : detail.answers.where((a) => a.flag != 'none').toList();

    final qualityPct = (detail.scan.sheetQuality * 100).round();

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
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
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'Page ${detail.scan.page} • Status: ${detail.scan.status.toUpperCase()}'
                        '${detail.scan.setLabel != null ? " • Set ${detail.scan.setLabel}" : ""}'
                        '${detail.scan.sheetQuality > 0 ? " • Quality $qualityPct%" : ""}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (es == null || (es.isSpare && es.studentId == null))
                  FilledButton.tonalIcon(
                    onPressed: onAssignStudent,
                    icon: const Icon(Icons.person_add_alt_1),
                    label: const Text('Assign'),
                  ),
                IconButton(
                  tooltip: 'Delete Scan',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await ref
                        .read(scannerControllerProvider.notifier)
                        .undoScan(exam, detail.scan.id);
                  },
                ),
              ],
            ),
            if (detail.scan.status == 'incomplete')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Missing second page: scan Page ${detail.scan.page == 1 ? 2 : 1} before scoring.',
                  style: TextStyle(color: cs.error, fontWeight: FontWeight.w600),
                ),
              ),
            if (exam.setCount > 0) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    needsSet ? 'Set Bubble Flagged — Pick Set: ' : 'Set: ',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: needsSet ? cs.error : null,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Wrap(
                    spacing: 6,
                    children: SheetLayout.setLabels
                        .take(exam.setCount)
                        .map((label) {
                      final selected = detail.scan.setLabel == label;
                      return ChoiceChip(
                        label: Text(label),
                        selected: selected,
                        onSelected: (_) {
                          ref
                              .read(scannerControllerProvider.notifier)
                              .correctSetLabel(
                                exam: exam,
                                scanId: detail.scan.id,
                                setLabel: label,
                              );
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ],
            if (questionsToShow.isNotEmpty) ...[
              const Divider(height: 20),
              FutureBuilder<ui.Image?>(
                future: loadWarpedImage(detail.scan.imagePath),
                builder: (context, snapshot) {
                  final warpedImg = snapshot.data;

                  return Column(
                    children: questionsToShow.map((ans) {
                      final finalOpts = (jsonDecode(ans.finalOptions) as List)
                          .map((e) => (e as num).toInt())
                          .toList();
                      final coverages = (jsonDecode(ans.fillScores) as List)
                          .map((e) => (e as num).toDouble())
                          .toList();
                      final localQ =
                          ((ans.question - 1) % exam.questionCount) + 1;
                      final rowSpec = template.questionByNumber(localQ);

                      final isMultipleSelected =
                          ans.status == 'multiple' || finalOpts.length >= 2;
                      final isBlankSelected =
                          finalOpts.isEmpty && ans.flag == 'none';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: ans.flag != 'none'
                                ? cs.error
                                : cs.outlineVariant,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Q${ans.question}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (ans.flag != 'none')
                                  Chip(
                                    label: Text(
                                      ans.status == 'multiple'
                                          ? 'MULTIPLE'
                                          : 'AMBIGUOUS',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: cs.onErrorContainer,
                                      ),
                                    ),
                                    backgroundColor: cs.errorContainer,
                                    visualDensity: VisualDensity.compact,
                                  )
                                else if (ans.reviewed)
                                  Chip(
                                    label: const Text(
                                      'REVIEWED',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                const Spacer(),
                                Text(
                                  coverages
                                      .asMap()
                                      .entries
                                      .map((e) =>
                                          '${SheetLayout.optionLabels[e.key]}:${(e.value * 100).round()}%')
                                      .join('  '),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                            if (warpedImg != null && rowSpec != null) ...[
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 58,
                                width: double.infinity,
                                child: CustomPaint(
                                  painter: _BubbleRowCropPainter(
                                    image: warpedImg,
                                    template: template,
                                    row: rowSpec,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                ...List.generate(exam.optionCount, (optIdx) {
                                  final selected = finalOpts.length == 1 &&
                                      finalOpts.first == optIdx;
                                  return ChoiceChip(
                                    label: Text(
                                      SheetLayout.optionLabels[optIdx],
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    selected: selected,
                                    onSelected: (_) {
                                      ref
                                          .read(
                                              scannerControllerProvider.notifier)
                                          .correctAnswer(
                                            exam: exam,
                                            scanId: detail.scan.id,
                                            answerId: ans.id,
                                            finalOptions: [optIdx],
                                            resolvedStatus: 'marked',
                                          );
                                    },
                                  );
                                }),
                                ChoiceChip(
                                  label: const Text('Blank'),
                                  selected: isBlankSelected,
                                  onSelected: (_) {
                                    ref
                                        .read(scannerControllerProvider.notifier)
                                        .correctAnswer(
                                          exam: exam,
                                          scanId: detail.scan.id,
                                          answerId: ans.id,
                                          finalOptions: const [],
                                          resolvedStatus: 'blank',
                                        );
                                  },
                                ),
                                ChoiceChip(
                                  label: const Text('Multiple'),
                                  selected: isMultipleSelected &&
                                      ans.flag == 'none',
                                  onSelected: (_) {
                                    // Preserve detected multiple options or pick top 2.
                                    var multi = finalOpts.length >= 2
                                        ? finalOpts
                                        : _topTwoIndices(
                                            coverages,
                                            exam.optionCount,
                                          );
                                    ref
                                        .read(scannerControllerProvider.notifier)
                                        .correctAnswer(
                                          exam: exam,
                                          scanId: detail.scan.id,
                                          answerId: ans.id,
                                          finalOptions: multi,
                                          resolvedStatus: 'multiple',
                                        );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  static List<int> _topTwoIndices(List<double> coverages, int optionCount) {
    final n = math.min(coverages.length, optionCount);
    if (n < 2) return const [0, 1];
    final order = List<int>.generate(n, (i) => i)
      ..sort((a, b) => coverages[b].compareTo(coverages[a]));
    return [order[0], order[1]]..sort();
  }
}

class _BubbleRowCropPainter extends CustomPainter {
  const _BubbleRowCropPainter({
    required this.image,
    required this.template,
    required this.row,
  });

  final ui.Image image;
  final SheetTemplate template;
  final TemplateQuestion row;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = image.width / template.canonicalWidth;
    final sy = image.height / template.canonicalHeight;

    final leftCanon = row.labelLeftX - 4.0;
    final rightCanon = (row.centers.isNotEmpty
            ? row.centers.last.x + row.radius + 6.0
            : leftCanon + 80.0);
    final centerY = row.centers.isNotEmpty ? row.centers.first.y : 500.0;
    final yPad = math.max(row.radius * 2.1, 14.0);

    final srcLeft = (leftCanon * sx).clamp(0.0, image.width - 1.0);
    final srcRight =
        (rightCanon * sx).clamp(srcLeft + 10.0, image.width.toDouble());
    final srcTop = ((centerY - yPad) * sy).clamp(0.0, image.height - 1.0);
    final srcBottom =
        ((centerY + yPad) * sy).clamp(srcTop + 10.0, image.height.toDouble());

    final srcRect = Rect.fromLTRB(srcLeft, srcTop, srcRight, srcBottom);
    final dstRect = Offset.zero & size;
    canvas.drawImageRect(
      image,
      srcRect,
      dstRect,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _BubbleRowCropPainter oldDelegate) =>
      image != oldDelegate.image || row.questionNumber != oldDelegate.row.questionNumber;
}

class _QuickStudentSearchDialog extends StatefulWidget {
  const _QuickStudentSearchDialog({required this.students});
  final List<Student> students;

  @override
  State<_QuickStudentSearchDialog> createState() =>
      _QuickStudentSearchDialogState();
}

class _QuickStudentSearchDialogState extends State<_QuickStudentSearchDialog> {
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
      title: const Text('Pick Student'),
      content: SizedBox(
        width: 380,
        height: 360,
        child: Column(
          children: [
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search PIN or Name',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final st = filtered[i];
                  return ListTile(
                    title: Text('${st.pin} · ${st.name}'),
                    subtitle: Text('Y${st.year} ${st.branch} ${st.classSection}'),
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
