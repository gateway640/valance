import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';

import '../../../core/utils/phone_normalizer.dart';

/// Standard target fields for student import.
enum StudentImportField {
  pin('PIN / Roll No', required: true),
  name('Student Name', required: true),
  year('Year', required: false),
  branch('Branch', required: false),
  section('Section', required: false),
  parentWhatsapp('Parent WhatsApp', required: false),
  consent('Consent', required: false),
  photo('Photo Filename', required: false);

  const StudentImportField(this.label, {required this.required});
  final String label;
  final bool required;
}

class ParsedTabularFile {
  const ParsedTabularFile({
    required this.headers,
    required this.rows,
    required this.suggestedMapping,
  });

  final List<String> headers;
  final List<List<ParsedCell>> rows;
  final Map<StudentImportField, int?> suggestedMapping;
}

class ParsedCell {
  const ParsedCell({
    required this.text,
    this.isScientificOrInvalidNumber = false,
  });

  final String text;
  final bool isScientificOrInvalidNumber;
}

class ValidatedStudentRow {
  const ValidatedStudentRow({
    required this.rowNumber,
    required this.pin,
    required this.name,
    required this.year,
    required this.branch,
    required this.classSection,
    required this.parentPhone,
    required this.consent,
    required this.photoFilename,
    required this.errors,
  });

  final int rowNumber;
  final String pin;
  final String name;
  final String year;
  final String branch;
  final String classSection;
  final String parentPhone;
  final bool consent;
  final String? photoFilename;
  final List<String> errors;

  bool get isValid => errors.isEmpty;
}

class ImportPreviewResult {
  const ImportPreviewResult({
    required this.rows,
    required this.validRows,
    required this.invalidRows,
  });

  final List<ValidatedStudentRow> rows;
  final List<ValidatedStudentRow> validRows;
  final List<ValidatedStudentRow> invalidRows;
}

/// Parses and validates `.csv` and `.xlsx` student rosters.
class StudentImportParser {
  StudentImportParser._();

  static const List<String> templateHeaders = [
    'pin',
    'name',
    'year',
    'branch',
    'section',
    'parent_whatsapp',
    'consent',
    'photo',
  ];

  /// Rich sample student dataset showcasing different PIN lengths so users can
  /// download CSV/Excel templates, inspect or edit them, and re-upload right back.
  static const List<List<String>> sampleStudentRows = [
    ['23CS0145', 'Ravi Kumar', '3', 'CSE', 'A', '9000000001', 'yes', ''],
    ['23CS0146', 'Sita Devi', '3', 'CSE', 'A', '9000000002', 'yes', ''],
    ['23CS0147', 'Arjun Reddy', '3', 'CSE', 'A', '9848011103', 'yes', ''],
    ['23CS0148', 'Ananya Sharma', '3', 'CSE', 'B', '9848011104', 'yes', ''],
    ['24EC001', 'Karthik Varma', '2', 'ECE', 'A', '9701222105', 'yes', ''],
    ['24EC002', 'Meghana Rao', '2', 'ECE', 'A', '9701222106', 'yes', ''],
    ['24EC003', 'Pranav Nair', '2', 'ECE', 'B', '9618333107', 'no', ''],
    ['22IT10094', 'Divya Patel', '4', 'IT', 'A', '9550444108', 'yes', ''],
    ['22IT10095', 'Siddharth Verma', '4', 'IT', 'A', '9440555109', 'yes', ''],
    ['2301A05010', 'Lakshmi Narayana', '3', 'MECH', 'A', '9390666110', 'yes', ''],
    ['2301A05011', 'Niharika Joshi', '3', 'MECH', 'B', '9177777111', 'yes', ''],
    ['2301A05012', 'Harsha Vardhan', '3', 'CIVIL', 'A', '9010888112', 'yes', ''],
  ];

  static String generateSampleCsvTemplate() {
    return Csv().encode([
      templateHeaders,
      ...sampleStudentRows,
    ]);
  }

  static Uint8List generateSampleXlsxTemplate() {
    final wb = Excel.createExcel();
    final sheetName = wb.getDefaultSheet() ?? 'Sheet1';
    final sheet = wb[sheetName];
    sheet.appendRow(templateHeaders.map((h) => TextCellValue(h)).toList());
    for (final row in sampleStudentRows) {
      sheet.appendRow(row.map((cell) => TextCellValue(cell)).toList());
    }
    final encoded = wb.encode();
    return Uint8List.fromList(encoded ?? const []);
  }

  static ParsedTabularFile parseCsvBytes(Uint8List bytes) {
    var content = utf8.decode(bytes, allowMalformed: true);
    if (content.startsWith('\uFEFF')) {
      content = content.substring(1);
    }
    final decoded = Csv(dynamicTyping: false, skipEmptyLines: true).decode(content);
    if (decoded.isEmpty) {
      return const ParsedTabularFile(
        headers: [],
        rows: [],
        suggestedMapping: {},
      );
    }

    final headers = decoded.first.map((c) => c.toString().trim()).toList();
    final dataRows = <List<ParsedCell>>[];
    for (var i = 1; i < decoded.length; i++) {
      final rawRow = decoded[i];
      if (rawRow.every((e) => e.toString().trim().isEmpty)) continue;
      final cells = List<ParsedCell>.generate(headers.length, (col) {
        final raw = col < rawRow.length ? rawRow[col].toString().trim() : '';
        return ParsedCell(
          text: raw,
          isScientificOrInvalidNumber: _looksScientific(raw),
        );
      });
      dataRows.add(cells);
    }

    return ParsedTabularFile(
      headers: headers,
      rows: dataRows,
      suggestedMapping: suggestColumnMapping(headers),
    );
  }

  static ParsedTabularFile parseXlsxBytes(Uint8List bytes) {
    final wb = Excel.decodeBytes(bytes);
    if (wb.tables.isEmpty) {
      return const ParsedTabularFile(
        headers: [],
        rows: [],
        suggestedMapping: {},
      );
    }
    final firstSheet = wb.tables.values.first;
    final sheetRows = firstSheet.rows;
    if (sheetRows.isEmpty) {
      return const ParsedTabularFile(
        headers: [],
        rows: [],
        suggestedMapping: {},
      );
    }

    final headerCells = sheetRows.first;
    final headers = headerCells
        .map((c) => _extractCellText(c).text.trim())
        .toList(growable: false);

    final dataRows = <List<ParsedCell>>[];
    for (var r = 1; r < sheetRows.length; r++) {
      final rawRow = sheetRows[r];
      final cells = List<ParsedCell>.generate(headers.length, (col) {
        final cell = col < rawRow.length ? rawRow[col] : null;
        return _extractCellText(cell);
      });
      if (cells.every((c) => c.text.trim().isEmpty && !c.isScientificOrInvalidNumber)) {
        continue;
      }
      dataRows.add(cells);
    }

    return ParsedTabularFile(
      headers: headers,
      rows: dataRows,
      suggestedMapping: suggestColumnMapping(headers),
    );
  }

  static ParsedCell _extractCellText(Data? cell) {
    if (cell == null || cell.value == null) {
      return const ParsedCell(text: '');
    }
    final fmtCode = cell.cellStyle?.numberFormat.formatCode ?? '';
    final isSciFormat = fmtCode.toUpperCase().contains('E+');

    switch (cell.value!) {
      case TextCellValue(:final value):
        final str = value.text?.trim() ?? value.toString().trim();
        return ParsedCell(
          text: str,
          isScientificOrInvalidNumber: isSciFormat || _looksScientific(str),
        );
      case IntCellValue(:final value):
        if (isSciFormat) {
          return ParsedCell(
            text: value.toString(),
            isScientificOrInvalidNumber: true,
          );
        }
        return ParsedCell(text: value.toString());
      case DoubleCellValue(:final value):
        // In Excel parser, IntCellValue handles pure integers and `.0`.
        // DoubleCellValue occurs on scientific notation `E` in XML or fractional floats.
        final asInt = value.truncateToDouble() == value;
        final text = asInt ? value.toInt().toString() : value.toString();
        return ParsedCell(
          text: text,
          isScientificOrInvalidNumber: true,
        );
      case BoolCellValue(:final value):
        return ParsedCell(text: value ? 'yes' : 'no');
      case FormulaCellValue(:final formula):
        return ParsedCell(
          text: formula.trim(),
          isScientificOrInvalidNumber: _looksScientific(formula),
        );
      case DateCellValue(:final year, :final month, :final day):
        return ParsedCell(text: '$year-$month-$day');
      case TimeCellValue(:final hour, :final minute):
        return ParsedCell(text: '$hour:$minute');
      case DateTimeCellValue(:final year, :final month, :final day):
        return ParsedCell(text: '$year-$month-$day');
    }
  }

  static bool _looksScientific(String text) {
    final t = text.trim();
    if (t.isEmpty) return false;
    return RegExp(r'^[+-]?\d+(?:\.\d+)?[eE][+-]?\d+$').hasMatch(t);
  }

  static Map<StudentImportField, int?> suggestColumnMapping(
    List<String> headers,
  ) {
    final normalized = headers
        .map((h) => h.trim().toLowerCase().replaceAll(RegExp(r'[\s_\-]+'), ''))
        .toList();

    int? findMatch(List<String> aliases) {
      for (var i = 0; i < normalized.length; i++) {
        if (aliases.contains(normalized[i])) return i;
      }
      for (var i = 0; i < normalized.length; i++) {
        if (aliases.any((a) => normalized[i].contains(a))) return i;
      }
      return null;
    }

    return {
      StudentImportField.pin: findMatch(['pin', 'rollno', 'roll', 'regno', 'id']),
      StudentImportField.name: findMatch(['name', 'studentname', 'fullname']),
      StudentImportField.year: findMatch(['year', 'yr', 'sem', 'semester']),
      StudentImportField.branch: findMatch(['branch', 'dept', 'department', 'course']),
      StudentImportField.section: findMatch(['section', 'classsection', 'sec']),
      StudentImportField.parentWhatsapp: findMatch([
        'parentwhatsapp',
        'whatsapp',
        'parentphone',
        'phone',
        'mobile',
        'parentmobile',
      ]),
      StudentImportField.consent: findMatch(['consent', 'whatsappconsent', 'agreed']),
      StudentImportField.photo: findMatch(['photo', 'photopath', 'image', 'photofile']),
    };
  }

  static ImportPreviewResult validate({
    required ParsedTabularFile file,
    required Map<StudentImportField, int?> mapping,
    Set<String> existingPins = const {},
  }) {
    final seenPins = <String>{};
    final validated = <ValidatedStudentRow>[];

    ParsedCell cellAt(List<ParsedCell> row, StudentImportField field) {
      final idx = mapping[field];
      if (idx == null || idx < 0 || idx >= row.length) {
        return const ParsedCell(text: '');
      }
      return row[idx];
    }

    for (var i = 0; i < file.rows.length; i++) {
      final row = file.rows[i];
      final rowNumber = i + 2; // 1-based spreadsheet row including header
      final errors = <String>[];

      final pinCell = cellAt(row, StudentImportField.pin);
      final pin = pinCell.text.trim();
      if (pin.isEmpty) {
        errors.add('Missing PIN');
      } else if (pinCell.isScientificOrInvalidNumber) {
        errors.add('PIN cannot use scientific or decimal number format');
      } else {
        final key = pin.toUpperCase();
        if (!seenPins.add(key)) {
          errors.add('Duplicate PIN "$pin" in file');
        }
      }

      final name = cellAt(row, StudentImportField.name).text.trim();
      if (name.isEmpty) {
        errors.add('Missing student name');
      }

      final year = cellAt(row, StudentImportField.year).text.trim();
      final branch = cellAt(row, StudentImportField.branch).text.trim();
      final section = cellAt(row, StudentImportField.section).text.trim();

      final phoneCell = cellAt(row, StudentImportField.parentWhatsapp);
      final rawPhone = phoneCell.text.trim();
      var normalizedPhone = '';
      if (rawPhone.isNotEmpty) {
        if (phoneCell.isScientificOrInvalidNumber) {
          errors.add('Phone uses scientific/decimal format ("$rawPhone")');
        } else {
          final norm = PhoneNormalizer.normalizeIndianMobile(rawPhone);
          if (norm == null) {
            errors.add('Invalid Indian mobile number ("$rawPhone")');
          } else {
            normalizedPhone = norm;
          }
        }
      }

      final consentRaw =
          cellAt(row, StudentImportField.consent).text.trim().toLowerCase();
      final consent = consentRaw == 'yes' ||
          consentRaw == 'y' ||
          consentRaw == 'true' ||
          consentRaw == '1';

      if (consent && normalizedPhone.isEmpty) {
        errors.add('Consent is yes but parent WhatsApp number is missing');
      }

      final photoRaw = cellAt(row, StudentImportField.photo).text.trim();
      final photoFilename = photoRaw.isEmpty ? null : photoRaw;

      validated.add(
        ValidatedStudentRow(
          rowNumber: rowNumber,
          pin: pin,
          name: name,
          year: year,
          branch: branch,
          classSection: section,
          parentPhone: normalizedPhone,
          consent: consent,
          photoFilename: photoFilename,
          errors: errors,
        ),
      );
    }

    return ImportPreviewResult(
      rows: validated,
      validRows: validated.where((r) => r.isValid).toList(),
      invalidRows: validated.where((r) => !r.isValid).toList(),
    );
  }
}
