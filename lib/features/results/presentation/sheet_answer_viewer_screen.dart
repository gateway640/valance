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
import '../../../core/utils/media_store.dart';
import '../../../core/utils/money_marks.dart';
import '../../../omr/template/sheet_template.dart';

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
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: dataAsync.when(
          data: (d) => d == null
              ? const Text('Sheet Viewer')
              : Text(
                  '${d.examStudent.snapshotPin} · ${d.examStudent.snapshotName}',
                  style: const TextStyle(fontSize: 15),
                ),
          loading: () => const Text('Loading…'),
          error: (_, _) => const Text('Error'),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _LegendDot(color: Colors.green.shade400, label: 'Correct'),
                const SizedBox(width: 8),
                _LegendDot(color: Colors.red.shade400, label: 'Wrong'),
                const SizedBox(width: 8),
                _LegendDot(color: Colors.amber.shade400, label: 'Flagged'),
                const SizedBox(width: 8),
                _LegendDot(color: Colors.blue.shade300, label: 'Key'),
              ],
            ),
          ),
        ],
      ),
      body: dataAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
        error: (e, _) => Center(
          child: Text(
            'Could not load sheet: $e',
            style: const TextStyle(color: Colors.white),
          ),
        ),
        data: (data) {
          if (data == null) {
            return const Center(
              child: Text(
                'No scan found for this student.',
                style: TextStyle(color: Colors.white70),
              ),
            );
          }
          if (data.imageBytes == null || data.imageBytes!.isEmpty) {
            return const Center(
              child: Text(
                'Sheet image not available.',
                style: TextStyle(color: Colors.white70),
              ),
            );
          }

          return FutureBuilder<ui.Image?>(
            future: _sheetImage == null
                ? _decodeImage(data.imageBytes!)
                : Future.value(_sheetImage),
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                );
              }
              final img = snap.data;
              if (img == null) {
                return const Center(
                  child: Text(
                    'Could not decode sheet image.',
                    style: TextStyle(color: Colors.white70),
                  ),
                );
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
                      color: Colors.grey.shade900,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Score: ${MarksUtils.formatHundredths(data.result!.score)} / ${MarksUtils.formatHundredths(data.result!.maxScore)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            '✓ ${data.result!.correct}   ✗ ${data.result!.wrong}   — ${data.result!.blank}',
                            style: TextStyle(
                              color: Colors.grey.shade300,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 8.0,
                      child: CustomPaint(
                        painter: _AnswerOverlayPainter(
                          image: img,
                          template: data.template,
                          answerByQ: data.answerByQ,
                          keyByQ: data.keyByQ,
                          flaggedQuestions: data.flaggedQuestions,
                        ),
                        child: const SizedBox(
                          width: double.infinity,
                          height: double.infinity,
                        ),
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

class _AnswerOverlayPainter extends CustomPainter {
  const _AnswerOverlayPainter({
    required this.image,
    required this.template,
    required this.answerByQ,
    required this.keyByQ,
    required this.flaggedQuestions,
  });

  final ui.Image image;
  final SheetTemplate template;
  final Map<int, List<int>> answerByQ;
  final Map<int, ({Set<int> opts, bool cancelled})> keyByQ;
  final Set<int> flaggedQuestions;

  @override
  void paint(Canvas canvas, Size size) {
    final imgW = image.width.toDouble();
    final imgH = image.height.toDouble();
    final scaleX = size.width / imgW;
    final scaleY = size.height / imgH;
    final fitScale = scaleX < scaleY ? scaleX : scaleY;
    final drawW = imgW * fitScale;
    final drawH = imgH * fitScale;
    final offsetX = (size.width - drawW) / 2;
    final offsetY = (size.height - drawH) / 2;

    final dst = Rect.fromLTWH(offsetX, offsetY, drawW, drawH);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, imgW, imgH),
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );

    final canonToImgX = imgW / template.canonicalWidth;
    final canonToImgY = imgH / template.canonicalHeight;

    double toCanvasX(double canonX) => offsetX + canonX * canonToImgX * fitScale;
    double toCanvasY(double canonY) => offsetY + canonY * canonToImgY * fitScale;
    final r = template.bubbleRadius *
        ((canonToImgX + canonToImgY) * 0.5) *
        fitScale;

    for (final row in template.questions) {
      final qNum = row.questionNumber;
      final chosen = answerByQ[qNum] ?? const [];
      final key = keyByQ[qNum];
      final isFlagged = flaggedQuestions.contains(qNum);

      for (var optIdx = 0; optIdx < row.centers.length; optIdx++) {
        final c = row.centers[optIdx];
        final cx = toCanvasX(c.x);
        final cy = toCanvasY(c.y);

        final studentChose = chosen.contains(optIdx);
        final isCorrect =
            key != null && (key.cancelled || key.opts.contains(optIdx));

        if (!studentChose && !isCorrect) continue;

        Color fillColor;
        Color strokeColor;
        String sym;

        if (isFlagged && studentChose) {
          fillColor = Colors.amber.withValues(alpha: 0.35);
          strokeColor = Colors.amber.shade400;
          sym = '?';
        } else if (key != null && key.cancelled) {
          fillColor = Colors.green.withValues(alpha: 0.25);
          strokeColor = Colors.green.shade400;
          sym = '✓';
        } else if (studentChose && isCorrect) {
          fillColor = Colors.green.withValues(alpha: 0.35);
          strokeColor = Colors.green.shade400;
          sym = '✓';
        } else if (studentChose && !isCorrect) {
          fillColor = Colors.red.withValues(alpha: 0.35);
          strokeColor = Colors.red.shade400;
          sym = '✗';
        } else {
          fillColor = Colors.blue.withValues(alpha: 0.20);
          strokeColor = Colors.blue.shade300;
          sym = '→';
        }

        final fillPaint = Paint()
          ..color = fillColor
          ..style = PaintingStyle.fill;
        final strokePaint = Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = (r * 0.18).clamp(1.0, 3.0);

        canvas.drawCircle(Offset(cx, cy), r * 0.85, fillPaint);
        canvas.drawCircle(Offset(cx, cy), r * 0.85, strokePaint);

        final tp = TextPainter(
          text: TextSpan(
            text: sym,
            style: TextStyle(
              color: strokeColor,
              fontSize: (r * 0.9).clamp(6.0, 16.0),
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(
          canvas,
          Offset(cx - tp.width / 2, cy - tp.height / 2),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AnswerOverlayPainter old) =>
      image != old.image ||
      answerByQ != old.answerByQ ||
      keyByQ != old.keyByQ ||
      flaggedQuestions != old.flaggedQuestions;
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
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        ),
      ],
    );
  }
}
