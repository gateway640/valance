import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/media_store.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../../omr/template/sheet_template.dart';
import '../../exams/presentation/exams_controller.dart';
import '../../results/presentation/widgets/sheet_answer_overlay_view.dart';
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
    final students =
        ref.read(studentsStreamProvider).value ?? const <Student>[];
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
        title: const Text('Review queue'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.sm),
            child: AppSegmentSwitch<bool>(
              selected: _showAllScans,
              options: const [
                (value: false, label: 'Flagged'),
                (value: true, label: 'All'),
              ],
              onChanged: (v) => setState(() => _showAllScans = v),
            ),
          ),
        ],
      ),
      body: ResponsiveBody(
        child: AsyncBody<Exam?>(
          value: examAsync,
          builder: (exam) {
            if (exam == null) {
              return const EmptyStateView(
                icon: LucideIcons.listChecks,
                title: 'Exam not found',
                subtitle: 'Unable to load review queue.',
              );
            }

            return AsyncBody<List<FlaggedScanDetail>>(
              value: queueAsync,
              builder: (allScans) {
                if (allScans.isEmpty) {
                  return const EmptyStateView(
                    icon: LucideIcons.scanLine,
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
                    icon: LucideIcons.badgeCheck,
                    title: 'No unresolved flags',
                    subtitle:
                        'Every scanned sheet is clear and ready for approval.',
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
                final template =
                    SheetTemplate.fromSheetLayout(layout, scale: 2.5);

                return ListView.builder(
                  padding: const EdgeInsets.all(AppSpace.md),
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
    final es = detail.examStudent;
    final title = es == null || es.snapshotName.isEmpty
        ? 'Unassigned (${es?.code ?? "Manual"})'
        : '${es.snapshotPin} · ${es.snapshotName}';

    final needsSet = exam.setCount > 0 &&
        (detail.scan.setLabel == null || detail.scan.setLabel!.isEmpty);

    final questionsToShow = showAllQuestions
        ? detail.answers
        : detail.answers.where((a) => a.flag != 'none').toList();

    final qualityPct = (detail.scan.sheetQuality * 100).round();

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      decoration: AppTheme.cardDecoration(radius: AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const AppIconBadge(
                  icon: LucideIcons.listChecks,
                  color: AppTheme.indigo,
                  background: AppTheme.indigoSoft,
                  size: 38,
                  iconSize: 18,
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Page ${detail.scan.page} • ${detail.scan.status}'
                        '${detail.scan.setLabel != null ? " • Set ${detail.scan.setLabel}" : ""}'
                        '${detail.scan.sheetQuality > 0 ? " • Quality $qualityPct%" : ""}',
                        style: AppTheme.tabular(
                          Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                if (es == null || (es.isSpare && es.studentId == null))
                  OutlinedButton.icon(
                    onPressed: onAssignStudent,
                    icon: const Icon(LucideIcons.userPlus, size: 16),
                    label: const Text('Assign'),
                  ),
                IconButton(
                  tooltip: 'Delete scan',
                  icon: const Icon(LucideIcons.trash2, size: 18),
                  onPressed: () async {
                    final confirm = await showAppConfirmDialog(
                      context: context,
                      title: 'Delete scan',
                      message: 'Remove this scanned sheet record?',
                      confirmLabel: 'Delete',
                      destructive: true,
                    );
                    if (confirm) {
                      await ref
                          .read(scannerControllerProvider.notifier)
                          .undoScan(exam, detail.scan.id);
                    }
                  },
                ),
              ],
            ),
            if (detail.scan.status == 'incomplete')
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.xs),
                child: Text(
                  'Missing page ${detail.scan.page == 1 ? 2 : 1} before scoring.',
                  style: const TextStyle(
                    color: AppTheme.danger,
                    fontWeight: FontWeight.w500,
                    fontSize: 12.5,
                  ),
                ),
              ),
            if (exam.setCount > 0) ...[
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  Text(
                    needsSet ? 'Pick set:' : 'Set:',
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      color:
                          needsSet ? AppTheme.danger : AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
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
              const Divider(height: AppSpace.lg),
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
                        margin: const EdgeInsets.only(bottom: AppSpace.xs),
                        padding: const EdgeInsets.all(AppSpace.sm),
                        decoration: BoxDecoration(
                          color: AppTheme.canvas,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(
                            color: ans.flag != 'none'
                                ? AppTheme.danger.withValues(alpha: 0.4)
                                : AppTheme.border,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Q${ans.question}',
                                  style: AppTheme.tabular(
                                    Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                                const SizedBox(width: AppSpace.xs),
                                if (ans.flag != 'none')
                                  AppStatusTag(
                                    label: ans.status == 'multiple'
                                        ? 'Multiple'
                                        : 'Ambiguous',
                                    foreground: AppTheme.danger,
                                    background: AppTheme.dangerSoft,
                                  )
                                else if (ans.reviewed)
                                  const AppStatusTag(
                                    label: 'Reviewed',
                                    foreground: AppTheme.primary,
                                    background: AppTheme.primarySoft,
                                  ),
                                const Spacer(),
                                Text(
                                  coverages
                                      .asMap()
                                      .entries
                                      .map((e) =>
                                          '${SheetLayout.optionLabels[e.key]}:${(e.value * 100).round()}%')
                                      .join('  '),
                                  style: AppTheme.tabular(
                                    Theme.of(context).textTheme.labelSmall,
                                  ),
                                ),
                              ],
                            ),
                            if (warpedImg != null && rowSpec != null) ...[
                              const SizedBox(height: AppSpace.xs),
                              Container(
                                height: 56,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.xs),
                                  border: Border.all(color: AppTheme.border),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: CustomPaint(
                                  painter: _BubbleRowCropPainter(
                                    image: warpedImg,
                                    template: template,
                                    row: rowSpec,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpace.xs),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                ...List.generate(exam.optionCount, (optIdx) {
                                  final selected = finalOpts.length == 1 &&
                                      finalOpts.first == optIdx;
                                  return ChoiceChip(
                                    label:
                                        Text(SheetLayout.optionLabels[optIdx]),
                                    selected: selected,
                                    onSelected: (_) {
                                      ref
                                          .read(scannerControllerProvider
                                              .notifier)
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
                                        .read(
                                            scannerControllerProvider.notifier)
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
                                    final multi = finalOpts.length >= 2
                                        ? finalOpts
                                        : _topTwoIndices(
                                            coverages,
                                            exam.optionCount,
                                          );
                                    ref
                                        .read(
                                            scannerControllerProvider.notifier)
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
    final resolved = SheetAnswerOverlayView.resolveRowImageCenters(
      qNum: row.questionNumber,
      image: image,
      template: template,
    );

    final double srcLeft;
    final double srcRight;
    final double srcTop;
    final double srcBottom;

    if (resolved != null && resolved.isNotEmpty) {
      srcLeft = (resolved.first.x - 32.0).clamp(0.0, image.width - 10.0);
      srcRight =
          (resolved.last.x + 20.0).clamp(srcLeft + 10.0, image.width.toDouble());
      final cy = resolved.first.y;
      srcTop = (cy - 18.0).clamp(0.0, image.height - 10.0);
      srcBottom = (cy + 18.0).clamp(srcTop + 10.0, image.height.toDouble());
    } else {
      final sx = image.width / template.canonicalWidth;
      final sy = image.height / template.canonicalHeight;

      final leftCanon = row.labelLeftX - 4.0;
      final rightCanon = (row.centers.isNotEmpty
          ? row.centers.last.x + row.radius + 6.0
          : leftCanon + 80.0);
      final centerY = row.centers.isNotEmpty ? row.centers.first.y : 500.0;
      final yPad = math.max(row.radius * 2.1, 14.0);

      srcLeft = (leftCanon * sx).clamp(0.0, image.width - 1.0);
      srcRight =
          (rightCanon * sx).clamp(srcLeft + 10.0, image.width.toDouble());
      srcTop = ((centerY - yPad) * sy).clamp(0.0, image.height - 1.0);
      srcBottom =
          ((centerY + yPad) * sy).clamp(srcTop + 10.0, image.height.toDouble());
    }

    final srcRect = Rect.fromLTRB(srcLeft, srcTop, srcRight, srcBottom);
    final scale = math.min(
      size.width / srcRect.width,
      size.height / srcRect.height,
    );
    final dstW = srcRect.width * scale;
    final dstH = srcRect.height * scale;
    final dstRect = Rect.fromLTWH(
      (size.width - dstW) / 2,
      (size.height - dstH) / 2,
      dstW,
      dstH,
    );
    canvas.drawImageRect(
      image,
      srcRect,
      dstRect,
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  @override
  bool shouldRepaint(covariant _BubbleRowCropPainter oldDelegate) =>
      image != oldDelegate.image ||
      row.questionNumber != oldDelegate.row.questionNumber;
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

    return AppDialog(
      title: 'Assign student',
      maxWidth: 420,
      content: SizedBox(
        height: 360,
        child: Column(
          children: [
            TextField(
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
                        return ListTile(
                          dense: true,
                          title: Text('${st.pin} · ${st.name}'),
                          subtitle: Text(
                            'Y${st.year} ${st.branch} ${st.classSection}',
                          ),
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
