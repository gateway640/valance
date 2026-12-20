import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/constants/app_constants.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../sheets/domain/sheet_pdf_generator.dart';
import 'question_paper_models.dart';

/// Normalizes AI-generated math/chemistry strings (LaTeX commands and Unicode
/// subscripts/arrows missing from Roboto-Regular.ttf) so the PDF never prints
/// missing-glyph boxes.
class PdfMathTextNormalizer {
  PdfMathTextNormalizer._();

  static const Map<String, String> _subscripts = {
    '₀': '0',
    '₁': '1',
    '₂': '2',
    '₃': '3',
    '₄': '4',
    '₅': '5',
    '₆': '6',
    '₇': '7',
    '₈': '8',
    '₉': '9',
    'ᵢ': 'i',
    'ⱼ': 'j',
    'ₙ': 'n',
    'ₓ': 'x',
  };

  static const Map<String, String> _superscripts = {
    '⁰': '^0',
    '⁴': '^4',
    '⁵': '^5',
    '⁶': '^6',
    '⁷': '^7',
    '⁸': '^8',
    '⁹': '^9',
    '⁺': '+',
    '⁻': '-',
  };

  static const Map<String, String> _symbols = {
    '→': '->',
    '⟶': '->',
    '←': '<-',
    '⇌': '<->',
    '↔': '<->',
    '⇒': '=>',
    '⇔': '<=>',
    '∝': '~',
    '∠': 'angle ',
    '△': 'Δ',
    '⊥': 'perp ',
    '∥': '||',
    '∇': 'del ',
    '∈': ' in ',
    '∉': ' not in ',
    '∪': ' U ',
    '∩': ' intersect ',
    '∅': 'empty set',
    '°C': '°C',
  };

  static String normalize(String input) {
    if (input.isEmpty) return '';
    var text = input.trim();

    // Unwrap common LaTeX wrappers like $x^2$ or \(x^2\) or \[x^2\]
    text = text.replaceAll(r'\(', '').replaceAll(r'\)', '');
    text = text.replaceAll(r'\[', '').replaceAll(r'\]', '');
    text = text.replaceAll(RegExp(r'\$\$?'), '');

    // Handle \frac{a}{b} -> (a)/(b) recursively up to 3 nesting levels
    final fracRe = RegExp(r'\\d?frac\{([^{}]+)\}\{([^{}]+)\}');
    for (var i = 0; i < 3; i++) {
      text = text.replaceAllMapped(fracRe, (m) => '(${m[1]})/(${m[2]})');
    }

    // Handle \sqrt{x} -> √(x)
    text = text.replaceAllMapped(
      RegExp(r'\\sqrt\{([^{}]+)\}'),
      (m) => '√(${m[1]})',
    );

    // Strip \text{...}, \mathrm{...}, \mathbf{...}, \vec{...}
    text = text.replaceAllMapped(
      RegExp(r'\\(?:text|mathrm|mathbf|mathit|operatorname)\{([^{}]*)\}'),
      (m) => m[1] ?? '',
    );
    text = text.replaceAllMapped(
      RegExp(r'\\vec\{([^{}]+)\}'),
      (m) => '${m[1]}_vec',
    );

    // Common LaTeX commands -> Roboto-supported glyphs / crisp ASCII
    const latexMap = <String, String>{
      r'\times': '×',
      r'\div': '÷',
      r'\pm': '±',
      r'\mp': '∓',
      r'\cdot': '·',
      r'\leq': '≤',
      r'\le': '≤',
      r'\geq': '≥',
      r'\ge': '≥',
      r'\neq': '≠',
      r'\ne': '≠',
      r'\approx': '≈',
      r'\infty': '∞',
      r'\degree': '°',
      r'\circ': '°',
      r'\alpha': 'α',
      r'\beta': 'β',
      r'\gamma': 'γ',
      r'\theta': 'θ',
      r'\lambda': 'λ',
      r'\mu': 'μ',
      r'\pi': 'π',
      r'\rho': 'ρ',
      r'\sigma': 'σ',
      r'\omega': 'ω',
      r'\tau': 'τ',
      r'\phi': 'φ',
      r'\psi': 'ψ',
      r'\varepsilon': 'ε',
      r'\epsilon': 'ε',
      r'\Omega': 'Ω',
      r'\Delta': 'Δ',
      r'\Sigma': 'Σ',
      r'\int': '∫',
      r'\partial': '∂',
      r'\rightarrow': '->',
      r'\to': '->',
      r'\leftarrow': '<-',
      r'\leftrightarrow': '<->',
      r'\Rightarrow': '=>',
      r'\propto': '~',
      r'\angle': 'angle ',
      r'\perp': 'perp ',
      r'\sin': 'sin',
      r'\cos': 'cos',
      r'\tan': 'tan',
      r'\cot': 'cot',
      r'\sec': 'sec',
      r'\csc': 'csc',
      r'\log': 'log',
      r'\ln': 'ln',
    };
    latexMap.forEach((cmd, rep) {
      text = text.replaceAll(cmd, rep);
    });

    text = text
        .replaceAll('^{2}', '²')
        .replaceAll('^{3}', '³')
        .replaceAll('^2', '²')
        .replaceAll('^3', '³');
    text = text.replaceAllMapped(RegExp(r'\^\{([^{}]+)\}'), (m) => '^${m[1]}');
    text = text.replaceAllMapped(RegExp(r'_\{([^{}]+)\}'), (m) => '_${m[1]}');
    text = text
        .replaceAll(r'\,', ' ')
        .replaceAll(r'\;', ' ')
        .replaceAll(r'\%', '%');

    _subscripts.forEach((k, v) => text = text.replaceAll(k, v));
    _superscripts.forEach((k, v) => text = text.replaceAll(k, v));
    _symbols.forEach((k, v) => text = text.replaceAll(k, v));

    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}

/// Clean, borderless editorial A4 PDF layout inspired by modern exam booklets:
/// generous whitespace, crisp hierarchy, soft fills, zero visual box clutter.
class QuestionPaperPdfGenerator {
  QuestionPaperPdfGenerator._();

  static const PdfColor _inkPrimary = PdfColor.fromInt(0xFF18181B);
  static const PdfColor _inkSecondary = PdfColor.fromInt(0xFF63666A);
  static const PdfColor _inkMuted = PdfColor.fromInt(0xFF9CA3AF);
  static const PdfColor _softWash = PdfColor.fromInt(0xFFF5F6F3);
  static const PdfColor _softLimeTint = PdfColor.fromInt(0xFFEBF4D3);
  static const PdfColor _accentLeaf = PdfColor.fromInt(0xFF4D7C0F);

  static Future<Uint8List> generateQuestionPaperPdf({
    required EamcetQuestionPaper paper,
    required SheetPdfFontBundle fonts,
    String collegeName = AppConstants.collegeName,
    String collegeLocation = AppConstants.collegeLocation,
    Uint8List? collegeLogoBytes,
    bool compactTwoColumn = false,
  }) async {
    final regular = pw.Font.ttf(fonts.regularTtf.buffer.asByteData());
    final bold = pw.Font.ttf(fonts.boldTtf.buffer.asByteData());
    final theme = pw.ThemeData.withFont(base: regular, bold: bold);

    final doc = pw.Document(
      theme: theme,
      title: paper.title,
      author: collegeName,
    );

    final logoImage =
        collegeLogoBytes != null ? pw.MemoryImage(collegeLogoBytes) : null;
    final dateStr = DateFormat('dd MMM yyyy').format(paper.createdAt);
    final grouped = paper.groupedBySection;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(30, 28, 30, 32),
        maxPages: 120,
        header: (ctx) {
          if (ctx.pageNumber == 1) return pw.SizedBox.shrink();
          return pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 12),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  PdfMathTextNormalizer.normalize(paper.title),
                  style: pw.TextStyle(
                    fontSize: 8.2,
                    fontWeight: pw.FontWeight.bold,
                    color: _inkMuted,
                  ),
                ),
                pw.Text(
                  PdfMathTextNormalizer.normalize(
                    '$collegeName  •  EAMCET ${paper.stream}',
                  ),
                  style: const pw.TextStyle(
                    fontSize: 8.2,
                    color: _inkMuted,
                  ),
                ),
              ],
            ),
          );
        },
        footer: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                PdfMathTextNormalizer.normalize('$collegeName  •  $dateStr'),
                style: const pw.TextStyle(fontSize: 8, color: _inkMuted),
              ),
              pw.Text(
                'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                  color: _inkSecondary,
                ),
              ),
            ],
          ),
        ),
        build: (ctx) {
          final widgets = <pw.Widget>[
            _buildCleanHeader(
              paper: paper,
              collegeName: collegeName,
              collegeLocation: collegeLocation,
              logoImage: logoImage,
              isAnswerKey: false,
            ),
            pw.SizedBox(height: 12),
          ];

          var partIndex = 1;
          for (final entry in grouped.entries) {
            final secQuestions = entry.value;
            final fromQ = secQuestions.first.number;
            final toQ = secQuestions.last.number;
            widgets.add(
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 8, bottom: 10),
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: pw.BoxDecoration(
                  color: _softWash,
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Row(
                  children: [
                    pw.Container(
                      width: 3,
                      height: 12,
                      margin: const pw.EdgeInsets.only(right: 8),
                      decoration: pw.BoxDecoration(
                        color: _accentLeaf,
                        borderRadius: pw.BorderRadius.circular(2),
                      ),
                    ),
                    pw.Text(
                      'PART $partIndex  ·  ${entry.key.toUpperCase()}',
                      style: pw.TextStyle(
                        fontSize: 9.8,
                        fontWeight: pw.FontWeight.bold,
                        color: _inkPrimary,
                      ),
                    ),
                    pw.Spacer(),
                    pw.Text(
                      'Q$fromQ – Q$toQ  (${secQuestions.length})',
                      style: const pw.TextStyle(
                        fontSize: 8.5,
                        color: _inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            );
            partIndex++;

            if (compactTwoColumn) {
              for (var i = 0; i < secQuestions.length; i += 2) {
                final left = secQuestions[i];
                final right =
                    i + 1 < secQuestions.length ? secQuestions[i + 1] : null;
                widgets.add(
                  pw.Wrap(
                    children: [
                      pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Expanded(
                            child: _buildQuestionBlock(left, compact: true),
                          ),
                          pw.SizedBox(width: 18),
                          pw.Expanded(
                            child: right == null
                                ? pw.SizedBox.shrink()
                                : _buildQuestionBlock(right, compact: true),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }
            } else {
              for (final q in secQuestions) {
                widgets.add(_buildQuestionBlock(q));
              }
            }
          }

          return widgets;
        },
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateAnswerKeyPdf({
    required EamcetQuestionPaper paper,
    required SheetPdfFontBundle fonts,
    String collegeName = AppConstants.collegeName,
    String collegeLocation = AppConstants.collegeLocation,
    Uint8List? collegeLogoBytes,
  }) async {
    final regular = pw.Font.ttf(fonts.regularTtf.buffer.asByteData());
    final bold = pw.Font.ttf(fonts.boldTtf.buffer.asByteData());
    final theme = pw.ThemeData.withFont(base: regular, bold: bold);

    final doc = pw.Document(
      theme: theme,
      title: '${paper.title} - Answer Key & Solutions',
      author: collegeName,
    );

    final logoImage =
        collegeLogoBytes != null ? pw.MemoryImage(collegeLogoBytes) : null;
    final dateStr = DateFormat('dd MMM yyyy').format(paper.createdAt);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(30, 28, 30, 32),
        maxPages: 120,
        header: (ctx) {
          if (ctx.pageNumber == 1) return pw.SizedBox.shrink();
          return pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 12),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  PdfMathTextNormalizer.normalize('${paper.title} — Answer Key'),
                  style: pw.TextStyle(
                    fontSize: 8.2,
                    fontWeight: pw.FontWeight.bold,
                    color: _inkMuted,
                  ),
                ),
                pw.Text(
                  PdfMathTextNormalizer.normalize(collegeName),
                  style: const pw.TextStyle(fontSize: 8.2, color: _inkMuted),
                ),
              ],
            ),
          );
        },
        footer: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                PdfMathTextNormalizer.normalize(
                  '$collegeName  •  Key & Solutions  •  $dateStr',
                ),
                style: const pw.TextStyle(fontSize: 8, color: _inkMuted),
              ),
              pw.Text(
                'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                  color: _inkSecondary,
                ),
              ),
            ],
          ),
        ),
        build: (ctx) {
          final widgets = <pw.Widget>[
            _buildCleanHeader(
              paper: paper,
              collegeName: collegeName,
              collegeLocation: collegeLocation,
              logoImage: logoImage,
              isAnswerKey: true,
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'ANSWER KEY',
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 0.6,
                color: _inkSecondary,
              ),
            ),
            pw.SizedBox(height: 6),
            _buildQuickKeyGrid(paper.questions),
            pw.SizedBox(height: 18),
            pw.Text(
              'SOLUTIONS',
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 0.6,
                color: _inkSecondary,
              ),
            ),
            pw.SizedBox(height: 8),
          ];

          for (final q in paper.questions) {
            final cleanAns = PdfMathTextNormalizer.normalize(
              q.options[q.correctIndex.clamp(0, q.options.length - 1)],
            );
            final cleanExpl = PdfMathTextNormalizer.normalize(
              q.explanation.isEmpty
                  ? 'Correct option is (${q.correctLetter}) $cleanAns.'
                  : q.explanation,
            );
            widgets.add(
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 10),
                child: pw.Wrap(
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.center,
                          children: [
                            pw.Text(
                              'Q${q.number}.',
                              style: pw.TextStyle(
                                fontSize: 9.8,
                                fontWeight: pw.FontWeight.bold,
                                color: _inkPrimary,
                              ),
                            ),
                            pw.SizedBox(width: 6),
                            pw.Container(
                              padding: const pw.EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: pw.BoxDecoration(
                                color: _softLimeTint,
                                borderRadius: pw.BorderRadius.circular(8),
                              ),
                              child: pw.Text(
                                'Ans: (${q.correctLetter}) $cleanAns',
                                style: pw.TextStyle(
                                  fontSize: 8.6,
                                  fontWeight: pw.FontWeight.bold,
                                  color: _accentLeaf,
                                ),
                              ),
                            ),
                            pw.Spacer(),
                            pw.Text(
                              PdfMathTextNormalizer.normalize(
                                '${q.section}  ·  ${q.topic}',
                              ),
                              style: const pw.TextStyle(
                                fontSize: 8,
                                color: _inkMuted,
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          cleanExpl,
                          style: const pw.TextStyle(
                            fontSize: 9,
                            color: _inkSecondary,
                            lineSpacing: 1.8,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }

          return widgets;
        },
      ),
    );

    return doc.save();
  }

  /// Borderless, modern editorial header centered around typography & clean fills.
  static pw.Widget _buildCleanHeader({
    required EamcetQuestionPaper paper,
    required String collegeName,
    required String collegeLocation,
    required pw.MemoryImage? logoImage,
    required bool isAnswerKey,
  }) {
    final totalQ = paper.questions.length;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            if (logoImage != null) ...[
              pw.Container(
                width: 32,
                height: 32,
                margin: const pw.EdgeInsets.only(right: 10),
                child: pw.Image(logoImage, fit: pw.BoxFit.contain),
              ),
            ],
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    PdfMathTextNormalizer.normalize(collegeName),
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: _inkPrimary,
                    ),
                  ),
                  if (collegeLocation.trim().isNotEmpty)
                    pw.Text(
                      PdfMathTextNormalizer.normalize(collegeLocation),
                      style: const pw.TextStyle(
                        fontSize: 8.2,
                        color: _inkSecondary,
                      ),
                    ),
                ],
              ),
            ),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 4,
              ),
              decoration: pw.BoxDecoration(
                color: _softLimeTint,
                borderRadius: pw.BorderRadius.circular(12),
              ),
              child: pw.Text(
                isAnswerKey
                    ? 'ANSWER KEY & SOLUTIONS'
                    : 'EAMCET ${paper.stream}',
                style: pw.TextStyle(
                  fontSize: 8.2,
                  fontWeight: pw.FontWeight.bold,
                  color: _accentLeaf,
                ),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Text(
          PdfMathTextNormalizer.normalize(paper.title),
          style: pw.TextStyle(
            fontSize: 15.5,
            fontWeight: pw.FontWeight.bold,
            color: _inkPrimary,
          ),
        ),
        pw.SizedBox(height: 5),
        pw.Text(
          '$totalQ Questions   •   Options A – D   •   Level: ${paper.difficulty}',
          style: const pw.TextStyle(
            fontSize: 9,
            color: _inkSecondary,
          ),
        ),
        if (!isAnswerKey) ...[
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  'PIN: ________________________',
                  style: const pw.TextStyle(fontSize: 8.8, color: _inkSecondary),
                ),
              ),
              pw.SizedBox(width: 16),
              pw.Expanded(
                flex: 2,
                child: pw.Text(
                  'Name: _________________________________________',
                  style: const pw.TextStyle(fontSize: 8.8, color: _inkSecondary),
                ),
              ),
            ],
          ),
        ],
        pw.SizedBox(height: 10),
        pw.Container(
          height: 1.2,
          color: _softWash,
        ),
      ],
    );
  }

  static pw.Widget _buildQuestionBlock(
    McqQuestionItem q, {
    bool compact = false,
  }) {
    final qText = PdfMathTextNormalizer.normalize(q.question);
    final opts = [
      for (var i = 0; i < 4; i++)
        PdfMathTextNormalizer.normalize(
          i < q.options.length ? q.options[i] : '',
        ),
    ];
    final fontSize = compact ? 8.6 : 9.9;
    final optSize = compact ? 8.2 : 9.3;
    final numWidth = compact ? 22.0 : 26.0;
    final canUseTwoColumnOpts =
        opts.every((o) => o.length <= (compact ? 15 : 26));

    return pw.Padding(
      padding: pw.EdgeInsets.only(bottom: compact ? 8.5 : 12.5),
      child: pw.Wrap(
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(
                    width: numWidth,
                    child: pw.Text(
                      '${q.number}.',
                      style: pw.TextStyle(
                        fontSize: fontSize,
                        fontWeight: pw.FontWeight.bold,
                        color: _inkPrimary,
                      ),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Text(
                      qText,
                      style: pw.TextStyle(
                        fontSize: fontSize,
                        color: _inkPrimary,
                        lineSpacing: compact ? 1.4 : 1.9,
                      ),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: compact ? 4 : 6),
              pw.Padding(
                padding: pw.EdgeInsets.only(left: numWidth),
                child: canUseTwoColumnOpts
                    ? pw.Column(
                        children: [
                          pw.Row(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Expanded(
                                child: _buildOptionLine('A', opts[0], optSize),
                              ),
                              pw.SizedBox(width: 10),
                              pw.Expanded(
                                child: _buildOptionLine('B', opts[1], optSize),
                              ),
                            ],
                          ),
                          pw.SizedBox(height: compact ? 2.5 : 4),
                          pw.Row(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Expanded(
                                child: _buildOptionLine('C', opts[2], optSize),
                              ),
                              pw.SizedBox(width: 10),
                              pw.Expanded(
                                child: _buildOptionLine('D', opts[3], optSize),
                              ),
                            ],
                          ),
                        ],
                      )
                    : pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < 4; i++)
                            pw.Padding(
                              padding: pw.EdgeInsets.only(
                                bottom: compact ? 2.0 : 3.2,
                              ),
                              child: _buildOptionLine(
                                SheetLayout.optionLabels[i],
                                opts[i],
                                optSize,
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildOptionLine(
    String letter,
    String text,
    double fontSize,
  ) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '($letter) ',
          style: pw.TextStyle(
            fontSize: fontSize,
            fontWeight: pw.FontWeight.bold,
            color: _inkSecondary,
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            text,
            style: pw.TextStyle(
              fontSize: fontSize,
              color: _inkPrimary,
              lineSpacing: 1.35,
            ),
          ),
        ),
      ],
    );
  }

  /// Borderless soft zebra-striped quick Answer Key table.
  static pw.Widget _buildQuickKeyGrid(List<McqQuestionItem> questions) {
    const cols = 5;
    final rows = <pw.TableRow>[];
    var rowIndex = 0;
    for (var start = 0; start < questions.length; start += cols) {
      final isAlt = rowIndex.isEven;
      final cells = <pw.Widget>[];
      for (var c = 0; c < cols; c++) {
        final idx = start + c;
        if (idx < questions.length) {
          final q = questions[idx];
          cells.add(
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    '${q.number}.',
                    style: const pw.TextStyle(
                      fontSize: 8.8,
                      color: _inkSecondary,
                    ),
                  ),
                  pw.Text(
                    q.correctLetter,
                    style: pw.TextStyle(
                      fontSize: 9.2,
                      fontWeight: pw.FontWeight.bold,
                      color: _accentLeaf,
                    ),
                  ),
                ],
              ),
            ),
          );
        } else {
          cells.add(pw.SizedBox());
        }
      }
      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: isAlt ? _softWash : null,
            borderRadius: pw.BorderRadius.circular(4),
          ),
          children: cells,
        ),
      );
      rowIndex++;
    }

    return pw.Table(children: rows);
  }
}
