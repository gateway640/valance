import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_zxing/flutter_zxing.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/scoring/omr_thresholds.dart';
import '../../../core/utils/code_codec.dart';
import 'omr_cv_types.dart';
import 'omr_cv_worker.dart';
import 'scan_pipeline_models.dart';

export 'omr_cv_types.dart';

/// High-level OMR frame processor combining OpenCV perspective warp & bubble scoring
/// with ZXing QR / Code 128 barcode decoding.
class OmrFrameProcessor {
  OmrFrameProcessor({OmrCvWorker? cvWorker})
      : _cvWorker = cvWorker ?? OmrCvWorker();

  final OmrCvWorker _cvWorker;

  Future<void> warmUp() async {
    await _cvWorker.ensureStarted();
  }

  Future<OmrFrameResult> processEncodedImage(
    Uint8List imageBytes, {
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
    String? expectedExamCode,
    bool encodeWarpedPng = true,
  }) async {
    final sw = Stopwatch()..start();
    final cvRes = await _cvWorker.processEncoded(
      bytes: imageBytes,
      layout: layout,
      thresholds: thresholds,
      encodeWarpedPng: encodeWarpedPng,
    );
    return _finalizeWithBarcode(
      cvRes: cvRes,
      layout: layout,
      expectedExamCode: expectedExamCode,
      totalSw: sw,
    );
  }

  Future<OmrFrameResult> processCameraFrame(
    OmrCameraFrameInput frame, {
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
    String? expectedExamCode,
    bool encodeWarpedPng = false,
  }) async {
    final sw = Stopwatch()..start();
    final cvRes = await _cvWorker.processCameraFrame(
      frame: frame,
      layout: layout,
      thresholds: thresholds,
      encodeWarpedPng: encodeWarpedPng,
    );
    return _finalizeWithBarcode(
      cvRes: cvRes,
      layout: layout,
      expectedExamCode: expectedExamCode,
      totalSw: sw,
    );
  }

  Future<OmrFrameResult> _finalizeWithBarcode({
    required CvWorkerResponse cvRes,
    required SheetLayout layout,
    required String? expectedExamCode,
    required Stopwatch totalSw,
  }) async {
    if (cvRes.status != ScanPipelineStatus.ready ||
        cvRes.warpedGrayBytes == null) {
      return OmrFrameResult(
        status: cvRes.status,
        instruction: cvRes.instruction,
        detectedMarkers: cvRes.detectedMarkers,
        blurVariance: cvRes.blurVariance,
        glareRatio: cvRes.glareRatio,
        sheetAreaRatio: cvRes.sheetAreaRatio,
        processingMs: totalSw.elapsedMilliseconds,
      );
    }

    final warpedGray = cvRes.warpedGrayBytes!;
    final barcode = await _decodeSheetBarcode(warpedGray, layout);
    if (barcode == null || !barcode.isValid) {
      return OmrFrameResult(
        status: ScanPipelineStatus.codeNotFound,
        instruction: 'Could not read sheet code — hold steady or pick student',
        detectedMarkers: cvRes.detectedMarkers,
        blurVariance: cvRes.blurVariance,
        glareRatio: cvRes.glareRatio,
        sheetAreaRatio: cvRes.sheetAreaRatio,
        processingMs: totalSw.elapsedMilliseconds,
        setClassification: cvRes.setClassification,
        questions: cvRes.questions,
        warpedGrayBytes: warpedGray,
        warpedPngBytes: cvRes.warpedPngBytes,
      );
    }

    final parsed = CodeCodec.tryParse(barcode.text);
    if (parsed == null) {
      return OmrFrameResult(
        status: ScanPipelineStatus.codeNotFound,
        instruction: 'Unrecognized code "${barcode.text}"',
        detectedMarkers: cvRes.detectedMarkers,
        blurVariance: cvRes.blurVariance,
        glareRatio: cvRes.glareRatio,
        sheetAreaRatio: cvRes.sheetAreaRatio,
        processingMs: totalSw.elapsedMilliseconds,
        rawBarcodeText: barcode.text,
        setClassification: cvRes.setClassification,
        questions: cvRes.questions,
        warpedGrayBytes: warpedGray,
        warpedPngBytes: cvRes.warpedPngBytes,
      );
    }

    if (expectedExamCode != null &&
        expectedExamCode.isNotEmpty &&
        parsed.examCode != expectedExamCode.toUpperCase()) {
      return OmrFrameResult(
        status: ScanPipelineStatus.wrongExam,
        instruction:
            'Wrong exam sheet (${parsed.examCode}, expected ${expectedExamCode.toUpperCase()})',
        detectedMarkers: cvRes.detectedMarkers,
        blurVariance: cvRes.blurVariance,
        glareRatio: cvRes.glareRatio,
        sheetAreaRatio: cvRes.sheetAreaRatio,
        processingMs: totalSw.elapsedMilliseconds,
        codePayload: parsed,
        rawBarcodeText: barcode.text,
      );
    }

    final mappedQuestions = _mapQuestionsToPage(
      cvRes.questions,
      layout: layout,
      page: parsed.page,
    );

    return OmrFrameResult(
      status: ScanPipelineStatus.ready,
      instruction: 'Sheet ready (${parsed.studentCode} · P${parsed.page})',
      detectedMarkers: cvRes.detectedMarkers,
      blurVariance: cvRes.blurVariance,
      glareRatio: cvRes.glareRatio,
      sheetAreaRatio: cvRes.sheetAreaRatio,
      processingMs: totalSw.elapsedMilliseconds,
      codePayload: parsed,
      rawBarcodeText: barcode.text,
      setClassification: cvRes.setClassification,
      questions: mappedQuestions,
      warpedGrayBytes: warpedGray,
      warpedPngBytes: cvRes.warpedPngBytes,
    );
  }

  static List<QuestionClassification> _mapQuestionsToPage(
    List<QuestionClassification> page1Measured, {
    required SheetLayout layout,
    required int page,
  }) {
    if (page == 1) return page1Measured;
    final page2Rows = layout.questionsForPage(2);
    final result = <QuestionClassification>[];
    for (var i = 0; i < page2Rows.length && i < page1Measured.length; i++) {
      final src = page1Measured[i];
      result.add(
        QuestionClassification(
          questionNumber: page2Rows[i].questionNumber,
          fillScores: src.fillScores,
          detectedOptions: src.detectedOptions,
          status: src.status,
          flag: src.flag,
        ),
      );
    }
    return result;
  }

  static Future<Barcode?> _decodeSheetBarcode(
    Uint8List warpedGray,
    SheetLayout layout,
  ) async {
    const w = SheetLayout.warpedWidthPx;
    const h = SheetLayout.warpedHeightPx;

    final codeRect = layout.codeRectMm;
    const padMm = 12.0;
    final leftPx = layout.mmToWarpedPxX(codeRect.left - padMm).clamp(0.0, w - 1.0);
    final topPx = layout.mmToWarpedPxY(codeRect.top - padMm).clamp(0.0, h - 1.0);
    final rightPx =
        layout.mmToWarpedPxX(codeRect.right + padMm).clamp(leftPx + 1.0, w.toDouble());
    final botPx =
        layout.mmToWarpedPxY(codeRect.bottom + padMm).clamp(topPx + 1.0, h.toDouble());

    final cropRect = Rect.fromLTRB(leftPx, topPx, rightPx, botPx);

    final primaryFormats = layout.codeType == SheetCodeType.code128
        ? {BarcodeFormat.code128}
        : {BarcodeFormat.qrCode};

    final readerPrimary = BarcodeReader(
      formats: primaryFormats,
      options: const ReaderOptions(
        tryHarder: true,
        tryRotate: true,
        tryInvert: false,
        tryDownscale: true,
      ),
    );

    final primary = await readerPrimary.readPixels(
      PixelBuffer(
        warpedGray,
        width: w,
        height: h,
        layout: PixelLayout.luminance,
        crop: cropRect,
      ),
    );
    if (primary != null && primary.isValid) {
      return primary;
    }

    const fallbackReader = BarcodeReader(
      formats: {BarcodeFormat.qrCode, BarcodeFormat.code128},
      options: ReaderOptions(
        tryHarder: true,
        tryRotate: true,
        tryInvert: false,
        tryDownscale: true,
        tryDenoise: true,
      ),
    );
    return fallbackReader.readPixels(
      PixelBuffer(
        warpedGray,
        width: w,
        height: h,
        layout: PixelLayout.luminance,
        crop: Rect.fromLTWH(0, 0, w.toDouble(), layout.mmToWarpedPxY(85.0)),
      ),
    );
  }

  Future<Uint8List> encodeGrayToPng(
    Uint8List grayBytes, {
    int width = SheetLayout.warpedWidthPx,
    int height = SheetLayout.warpedHeightPx,
  }) {
    return _cvWorker.encodeGrayToPng(grayBytes, width: width, height: height);
  }

  void dispose() {
    _cvWorker.dispose();
  }
}
