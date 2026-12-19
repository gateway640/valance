import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/media_store.dart';
import '../../../core/utils/money_marks.dart';
import '../../../omr/template/sheet_template.dart';
import 'widgets/sheet_answer_overlay_view.dart';

/// Loads all data needed to render the answer-overlay sheet viewer.
final _sheetViewerDataProvider = FutureProvider.autoDispose
    .family<_SheetViewerData?, int>((ref, examStudentId) async {
  final db = ref.watch(appDatabaseProvider);
  final examRepo = ref.watch(examRepositoryProvider);

  final es = await (db.select(db.examStudents)
        ..where((t) => t.id.equals(examStudentId)))
      .getSingleOrNull();
  if (es == null) return null;

  final exam = await examRepo.getExam(es.examId);
  if (exam == null) return null;

  final scans = await (db.select(db.scans)
        ..where((t) => t.examStudentId.equals(examStudentId))
        ..where((t) => t.examId.equals(es.examId))
        ..orderBy([(t) => OrderingTerm.asc(t.page)]))
      .get();
  if (scans.isEmpty) return null;

  final page1Scan = scans.firstWhere(
    (s) => s.page == 1,
    orElse: () => scans.first,
  );
  final answers = await (db.select(db.answers)
        ..where((t) => t.scanId.equals(page1Scan.id))
        ..orderBy([(t) => OrderingTerm.asc(t.question)]))
      .get();

  final setName = exam.setCount == 0
      ? 'none'
      : (page1Scan.setLabel ?? 'none');
  final keyRows = await (db.select(db.answerKeys)
        ..where((t) => t.examId.equals(es.examId))
        ..where((t) => t.setName.equals(setName)))
      .get();
  final keyByQ = <int, ({Set<int> opts, bool cancelled})>{};
  for (final k in keyRows) {
    final opts = (jsonDecode(k.correctOptions) as List)
        .map((e) => (e as num).toInt())
        .toSet();
    keyByQ[k.question] = (opts: opts, cancelled: k.cancelled);
  }

  final result = await (db.select(db.results)
        ..where((t) => t.examStudentId.equals(examStudentId)))
      .getSingleOrNull();

  final imageBytes = await MediaStore.readBytes(page1Scan.imagePath);

  final answerByQ = <int, List<int>>{};
  final flaggedQuestions = <int>{};
  for (final a in answers) {
    final opts = (jsonDecode(a.finalOptions) as List)
        .map((e) => (e as num).toInt())
        .toList();
    answerByQ[a.question] = opts;
    if (a.flag != 'none') {
      flaggedQuestions.add(a.question);
    }
  }

  final layout = SheetLayout(
    questionCount: exam.questionCount,
    optionCount: exam.optionCount,
    setCount: exam.setCount,
    codeType: SheetCodeType.fromDb(exam.codeType),
    includePhoto: exam.includePhoto,
    version: exam.layoutVersion,
  );

  return _SheetViewerData(
    exam: exam,
    examStudent: es,
    result: result,
    template: SheetTemplate.fromSheetLayout(layout, scale: 2.5),
    imageBytes: imageBytes,
    answerByQ: answerByQ,
    keyByQ: keyByQ,
    flaggedQuestions: flaggedQuestions,
  );
});

class _SheetViewerData {
  const _SheetViewerData({
    required this.exam,
    required this.examStudent,
    required this.result,
    required this.template,
    required this.imageBytes,
    required this.answerByQ,
    required this.keyByQ,
    required this.flaggedQuestions,
  });

  final Exam exam;
  final ExamStudent examStudent;
  final Result? result;
  final SheetTemplate template;
  final Uint8List? imageBytes;
  final Map<int, List<int>> answerByQ;
  final Map<int, ({Set<int> opts, bool cancelled})> keyByQ;
  final Set<int> flaggedQuestions;
}

/// Full-screen OMR sheet viewer overlaying student answers and answer key
/// onto the warped sheet image (green = correct, red = wrong, yellow = flagged,
/// blue = missed key).
class SheetAnswerViewerScreen extends ConsumerStatefulWidget {
  const SheetAnswerViewerScreen({
    super.key,
    required this.examStudentId,
  });

  final int examStudentId;

  @override
  ConsumerState<SheetAnswerViewerScreen> createState() =>
      _SheetAnswerViewerScreenState();
}

class _SheetAnswerViewerScreenState
    extends ConsumerState<SheetAnswerViewerScreen> {
  ui.Image? _sheetImage;

  @override
  void dispose() {
    _sheetImage?.dispose();
    super.dispose();
  }

  Future<ui.Image?> _decodeImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(
      _sheetViewerDataProvider(widget.examStudentId),
    );

    return Scaffold(
      backgroundColor: AppTheme.canvas,
      appBar: AppBar(
        title: dataAsync.when(
          data: (d) => d == null
              ? const Text('Sheet viewer')
              : Text(
                  '${d.examStudent.snapshotPin} · ${d.examStudent.snapshotName}',
                  style: const TextStyle(fontSize: 15),
                ),
          loading: () => const Text('Loading'),
          error: (_, _) => const Text('Error'),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: const [
                _LegendDot(color: AppTheme.emerald, label: 'Correct'),
                SizedBox(width: 8),
                _LegendDot(color: AppTheme.danger, label: 'Wrong'),
                SizedBox(width: 8),
                _LegendDot(color: AppTheme.warning, label: 'Flag'),
                SizedBox(width: 8),
                _LegendDot(color: AppTheme.primary, label: 'Key'),
              ],
            ),
          ),
        ],
      ),
      body: dataAsync.when(
        loading: () => const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: AppTheme.primary,
            ),
          ),
        ),
        error: (e, _) => Center(
          child: Text('Could not load sheet: $e'),
        ),
        data: (data) {
          if (data == null) {
            return const Center(child: Text('No scan found for this student.'));
          }
          if (data.imageBytes == null || data.imageBytes!.isEmpty) {
            return const Center(child: Text('Sheet image not available.'));
          }

          return FutureBuilder<ui.Image?>(
            future: _sheetImage == null
                ? _decodeImage(data.imageBytes!)
                : Future.value(_sheetImage),
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppTheme.primary,
                    ),
                  ),
                );
              }
              final img = snap.data;
              if (img == null) {
                return const Center(child: Text('Could not decode sheet image.'));
              }
              if (_sheetImage == null) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _sheetImage = img);
                });
              }

              return Column(
                children: [
                  if (data.result != null)
                    Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        color: AppTheme.surface,
                        border: Border(
                          top: BorderSide(color: AppTheme.border),
                          bottom: BorderSide(color: AppTheme.border),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.md,
                        vertical: AppSpace.xs,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Score: ${MarksUtils.formatHundredths(data.result!.score)} / ${MarksUtils.formatHundredths(data.result!.maxScore)}',
                            style: AppTheme.tabular(
                              Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          Text(
                            'C ${data.result!.correct}  •  W ${data.result!.wrong}  •  B ${data.result!.blank}',
                            style: AppTheme.tabular(
                              Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.all(AppSpace.xs),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: AppTheme.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SheetAnswerOverlayView(
                        image: img,
                        template: data.template,
                        answerByQ: data.answerByQ,
                        keyByQ: data.keyByQ,
                        flaggedQuestions: data.flaggedQuestions,
                        hasAnswerKey: data.keyByQ.isNotEmpty,
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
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
        const SizedBox(width: 3),
        Text(
          label,
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
        ),
      ],
    );
  }
}
