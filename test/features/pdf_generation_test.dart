import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/layout/sheet_layout.dart';
import 'package:valance/features/sheets/domain/sheet_pdf_generator.dart';

void main() {
  test('generates classic red/pink + black QR & Code128 PDFs, 160Q/200Q single-page sheets, spares, and split-by-section batches', () async {
    final reg = await File('assets/fonts/Roboto-Regular.ttf').readAsBytes();
    final bold = await File('assets/fonts/Roboto-Bold.ttf').readAsBytes();
    final fonts = SheetPdfFontBundle(regularTtf: reg, boldTtf: bold);

    final exam = SheetExamRenderData(
      examCode: 'EX1234',
      examName: 'EAPCET Mock 1',
      examType: 'EAPCET',
      subject: 'Physics, Chemistry & Maths',
      examDate: DateTime(2026, 12, 14),
      maxMarksHundredths: 16000,
      collegeName: 'Sri Venkateswara College of Engineering',
      collegeAddress: 'Tirupati, AP',
    );

    const students = [
      SheetStudentRenderData(
        studentCode: 'ST0001',
        isSpare: false,
        pin: '23CS0145', // 8 chars
        name: 'Ravi Kumar Reddy with a very long full name that shrinks cleanly',
        year: '3',
        branch: 'CSE',
        classSection: 'A',
      ),
      SheetStudentRenderData(
        studentCode: 'ST0002',
        isSpare: false,
        pin: '24EC001', // 7 chars
        name: 'Sita Devi',
        year: '3',
        branch: 'ECE',
        classSection: 'B',
      ),
      SheetStudentRenderData(
        studentCode: 'ST0003',
        isSpare: false,
        pin: '2301A05012', // 10 chars
        name: 'Harsha Vardhan',
        year: '3',
        branch: 'CSE',
        classSection: 'A',
      ),
      SheetStudentRenderData(
        studentCode: 'SP0001',
        isSpare: true,
        pin: '',
        name: '',
        year: '',
        branch: '',
        classSection: '',
      ),
    ];

    final progressCalls = <(int, int)>[];
    final pdf160 = await SheetPdfGenerator.generatePdf(
      layout: SheetLayout(
        questionCount: 160,
        optionCount: 4,
        setCount: 4,
        codeType: SheetCodeType.qr,
      ),
      exam: exam,
      students: students,
      fonts: fonts,
      runInIsolate: true,
      onProgress: (done, total) => progressCalls.add((done, total)),
    );

    expect(pdf160.length, greaterThan(4000));
    expect(String.fromCharCodes(pdf160.take(5)), '%PDF-');
    expect(progressCalls, isNotEmpty);
    expect(progressCalls.last.$1, 4);
    expect(progressCalls.last.$2, 4);

    // Also verify dense 200Q 5-option single-page PDF compiles cleanly.
    final pdf200 = await SheetPdfGenerator.generatePdf(
      layout: SheetLayout(
        questionCount: 200,
        optionCount: 5,
        setCount: 4,
        codeType: SheetCodeType.qr,
      ),
      exam: exam,
      students: [students.first],
      fonts: fonts,
      runInIsolate: false,
    );
    expect(String.fromCharCodes(pdf200.take(5)), '%PDF-');

    final splitMap = await SheetPdfGenerator.generateSplitBySection(
      layout: SheetLayout(
        questionCount: 75, // JEE Main
        optionCount: 5,
        setCount: 0,
        codeType: SheetCodeType.code128,
      ),
      exam: exam,
      students: students,
      fonts: fonts,
    );
    expect(splitMap.keys, containsAll(['Y3_CSE_Sec_A', 'Y3_ECE_Sec_B', 'Spare_Sheets']));
    for (final bytes in splitMap.values) {
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    }
  });
}
