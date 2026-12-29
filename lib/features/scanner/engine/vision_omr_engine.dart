import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import '../../templates/domain/layout_calculator.dart';
import '../../templates/pdf/aruco_renderer.dart';
import 'omr_engine.dart';
import 'qr_payload_codec.dart';
import 'synthetic_sheet_renderer.dart';

/// Estimativa rápida em baixa resolução usada pelo stream de auto-captura da
/// câmera ao vivo (`US-11`).
class QuickLockEstimate {
  const QuickLockEstimate({
    required this.markersDetected,
    required this.isSharp,
    required this.blurVariance,
    required this.markerCenters,
  });

  final int markersDetected;
  final bool isSharp;
  final double blurVariance;
  final List<({double x, double y})> markerCenters;

  bool get isLocked => markersDetected == 4 && isSharp;
}

class _OmrIsolateRequest {
  const _OmrIsolateRequest({
    required this.imageBytes,
    required this.specJson,
    required this.tMarkThreshold,
    required this.laplacianMinVar,
    this.fallbackQrRaw,
  });

  final Uint8List imageBytes;
  final String specJson;
  final double tMarkThreshold;
  final double laplacianMinVar;
  final String? fallbackQrRaw;
}

OmrScanResult _runVisionPipelineInIsolate(_OmrIsolateRequest req) {
  final decoded = img.decodeImage(req.imageBytes);
  if (decoded == null) {
    throw const FormatException('Não foi possível decodificar a imagem.');
  }
  final spec = TemplateSpec.fromJsonString(req.specJson);
  final fallbackQr =
      req.fallbackQrRaw != null ? QrPayloadCodec.tryDecode(req.fallbackQrRaw!) : null;
  return const VisionOmrEngine().processImage(
    image: decoded,
    spec: spec,
    tMarkThreshold: req.tMarkThreshold,
    laplacianMinVar: req.laplacianMinVar,
    qrPayload: fallbackQr,
  );
}

class _Point2D {
  const _Point2D(this.x, this.y);
  final double x;
  final double y;
}

class _DetectedMarker {
  const _DetectedMarker({
    required this.id,
    required this.center,
  });

  final int id;
  final _Point2D center;
}

/// Motor OMR real em nível de pixel (100% Dart puro com `package:image`).
///
/// Executa o pipeline completo especificado em `docs/04-omr-visao-e-testes.md`:
/// 1. Conversão para luminância + checagem de nitidez (variância Laplaciana);
/// 2. Limiarização adaptativa via imagem integral (imune a sombras diagonais);
/// 3. Busca de componentes conectados e identificação oficial ArUco `DICT_4X4_50`;
/// 4. Homografia 4-pontos (`8×8` com pivoteamento parcial) + warp bilinear;
/// 5. Remoção de sombra por divisão pelo fundo borrado (`gray / boxBlur`);
/// 6. Amostragem radial interna (`sampleInnerRatio = 0.72`) e classificação
///    adaptativa (`MARKED`, `BLANK`, `MULTIPLE`, `AMBIGUOUS`).
class VisionOmrEngine implements OmrEngine {
  const VisionOmrEngine();

  @override
  String get engineName => 'Vision OMR (ArUco + Homografia real)';

  @override
  bool get isNativeCameraReady => true;

  @override
  Future<OmrScanResult> processImageBytes({
    required Uint8List imageBytes,
    required Exam exam,
    required TemplateSpec spec,
    double tMarkThreshold = 0.28,
    double laplacianMinVar = 35.0,
    QrPayload? fallbackQrPayload,
  }) async {
    final req = _OmrIsolateRequest(
      imageBytes: imageBytes,
      specJson: spec.toJsonString(),
      tMarkThreshold: tMarkThreshold,
      laplacianMinVar: laplacianMinVar,
      fallbackQrRaw: fallbackQrPayload?.encode(),
    );
    if (kIsWeb) {
      return _runVisionPipelineInIsolate(req);
    }
    return compute(_runVisionPipelineInIsolate, req);
  }

  /// Execução síncrona em nível de pixel (ideal para testes e `Isolate`).
  OmrScanResult processImage({
    required img.Image image,
    required TemplateSpec spec,
    double tMarkThreshold = 0.28,
    double laplacianMinVar = 35.0,
    QrPayload? qrPayload,
    bool includeRectifiedJpeg = true,
  }) {
    final sw = Stopwatch()..start();

    final gray = _toGrayscale(image);
    final w = image.width;
    final h = image.height;

    // 1. Checagem de nitidez via variância do Laplaciano 3×3.
    final blurVar = computeLaplacianVariance(gray, w, h);
    if (blurVar < laplacianMinVar) {
      throw BlurryImageException(variance: blurVar, minVariance: laplacianMinVar);
    }

    // 2. Detecção real dos 4 marcadores ArUco DICT_4X4_50 (IDs 0..3).
    final markers = _detectArucoMarkers(gray, w, h);
    final byId = <int, _DetectedMarker>{for (final m in markers) m.id: m};
    if (byId.length < 4 ||
        !byId.containsKey(0) ||
        !byId.containsKey(1) ||
        !byId.containsKey(2) ||
        !byId.containsKey(3)) {
      throw FiducialDetectionException(
        foundIds: byId.keys.toList()..sort(),
      );
    }

    final layout = spec.computedLayout ??
        LayoutCalculator.calculate(spec).computedLayout;

    // 3. Homografia 4-pontos mapeando centros (0=TL, 1=TR, 2=BR, 3=BL)
    //    para o retângulo canônico em `pxPerMm = 6.0`.
    const warpPxPerMm = 6.0;
    final warpW = (layout.fiducialBoxWidthMm * warpPxPerMm).round();
    final warpH = (layout.fiducialBoxHeightMm * warpPxPerMm).round();

    final dstPts = [
      const _Point2D(0, 0),
      _Point2D(warpW - 1.0, 0),
      _Point2D(warpW - 1.0, warpH - 1.0),
      _Point2D(0, warpH - 1.0),
    ];
    final srcPts = [
      byId[0]!.center,
      byId[1]!.center,
      byId[2]!.center,
      byId[3]!.center,
    ];

    // Matriz inversa: mapeia coordenadas de destino (canônicas) -> origem.
    final hDstToSrc = _solveHomography(dstPts, srcPts);
    final warped = _warpGrayscale(gray, w, h, hDstToSrc, warpW, warpH);

    // 4. Remoção de sombra / iluminação desigual via divisão por fundo local.
    final blurRadius = math.max(15, (warpW * 0.04).round());
    final normalized = _normalizeIllumination(warped, warpW, warpH, blurRadius);

    // 5. Amostragem radial interna (0.72 * r) de todas as bolhas.
    final innerRatio = spec.bubbleStyle.sampleInnerRatio;
    final allScores = <double>[];

    double sampleBubbleScore(NormalizedBubble b) {
      final cx = b.cx * (warpW - 1);
      final cy = b.cy * (warpH - 1);
      final r = math.max(2.0, b.r * warpW * innerRatio);
      return _sampleDiskDarkness(normalized, warpW, warpH, cx, cy, r);
    }

    final questionRaw = <int, List<({String value, double score})>>{};
    final discIntRaw = <({String value, double score})>[];
    final discDecRaw = <({String value, double score})>[];

    for (final group in layout.bubbles) {
      final samples = <({String value, double score})>[];
      for (final b in group.bubbles) {
        final s = sampleBubbleScore(b);
        samples.add((value: b.value, score: s));
        allScores.add(s);
      }
      if (group.kind == 'question' && group.questionNumber != null) {
        questionRaw[group.questionNumber!] = samples;
      } else if (group.kind == 'discursive_integer') {
        discIntRaw.addAll(samples);
      } else if (group.kind == 'discursive_decimal') {
        discDecRaw.addAll(samples);
      }
    }

    final rollRaw = <int, List<({String value, double score})>>{};
    for (final col in layout.rollDigits) {
      final samples = <({String value, double score})>[];
      for (final b in col.bubbles) {
        final s = sampleBubbleScore(b);
        samples.add((value: b.value, score: s));
        allScores.add(s);
      }
      rollRaw[col.digitIndex] = samples;
    }

    // Baseline dinâmico = percentil 20 das bolhas (nível de bolha vazia).
    allScores.sort();
    final baseline = allScores.isEmpty
        ? 0.0
        : allScores[(allScores.length * 0.20).floor().clamp(0, allScores.length - 1)];

    final tMark = tMarkThreshold;
    final tMaybe = tMark * 0.34;
    const gapDominant = 0.10;

    QuestionReadResult classify(List<({String value, double score})> samples) {
      final deltas = samples
          .map((e) => (value: e.value, delta: math.max(0.0, e.score - baseline)))
          .toList()
        ..sort((a, b) => b.delta.compareTo(a.delta));

      if (deltas.isEmpty) {
        return const QuestionReadResult(
          state: BubbleReadState.blank,
          selected: [],
          confidence: 0.99,
        );
      }

      final marked = deltas.where((d) => d.delta >= tMark).toList();
      final top1 = deltas[0];
      final top2 = deltas.length > 1 ? deltas[1] : (value: '', delta: 0.0);

      if (marked.isEmpty && top1.delta < tMaybe) {
        return QuestionReadResult(
          state: BubbleReadState.blank,
          selected: const [],
          confidence: (1.0 - top1.delta).clamp(0.5, 0.99),
        );
      }

      if (marked.length >= 2) {
        return QuestionReadResult(
          state: BubbleReadState.multiple,
          selected: marked.map((m) => m.value).toList(),
          confidence: (1.0 - (top1.delta - top2.delta)).clamp(0.2, 0.6),
        );
      }

      if (marked.length == 1 && (top1.delta - top2.delta) >= gapDominant) {
        return QuestionReadResult(
          state: BubbleReadState.marked,
          selected: [top1.value],
          confidence: (0.65 + (top1.delta - top2.delta)).clamp(0.65, 0.99),
        );
      }

      return QuestionReadResult(
        state: BubbleReadState.ambiguous,
        selected: [top1.value],
        confidence: (0.40 + top1.delta).clamp(0.35, 0.70),
      );
    }

    final answers = <int, QuestionReadResult>{};
    for (final entry in questionRaw.entries) {
      answers[entry.key] = classify(entry.value);
    }

    String? detectedRoll;
    if (rollRaw.isNotEmpty) {
      final buf = StringBuffer();
      var valid = true;
      for (var d = 0; d < rollRaw.length; d++) {
        final res = classify(rollRaw[d]!);
        if (res.state == BubbleReadState.marked && res.selected.isNotEmpty) {
          buf.write(res.selected.first);
        } else {
          valid = false;
          buf.write('?');
        }
      }
      detectedRoll = valid ? buf.toString() : buf.toString();
    }

    var discursiveScore = 0.0;
    if (discIntRaw.isNotEmpty) {
      final intRes = classify(discIntRaw);
      if (intRes.state == BubbleReadState.marked && intRes.selected.isNotEmpty) {
        discursiveScore += int.tryParse(intRes.selected.first) ?? 0;
      }
    }
    if (discDecRaw.isNotEmpty) {
      final decRes = classify(discDecRaw);
      if (decRes.state == BubbleReadState.marked && decRes.selected.isNotEmpty) {
        final parsed = double.tryParse('0${decRes.selected.first}') ?? 0.0;
        discursiveScore += parsed;
      }
    }

    // 6. Leitura real do QR Code na região `qrRegion` da imagem retificada (quando habilitado).
    final decodedQr = spec.qr.enabled
        ? _decodeQrFromWarped(
            warped: warped,
            normalized: normalized,
            warpW: warpW,
            warpH: warpH,
            qrRegion: layout.qrRegion,
            srcGray: gray,
            srcW: w,
            srcH: h,
            hDstToSrc: hDstToSrc,
          )
        : null;

    sw.stop();

    return OmrScanResult(
      qrPayload: decodedQr ?? qrPayload,
      detectedRoll: detectedRoll,
      answers: answers,
      discursiveScore: discursiveScore,
      processingTimeMs: sw.elapsedMilliseconds,
      blurVariance: blurVar,
      markersDetected: 4,
      rectifiedImageJpeg: includeRectifiedJpeg
          ? _encodeWarpedJpeg(warped, warpW, warpH)
          : null,
    );
  }

  /// Estimativa leve (downsampled) para auto-captura no stream da câmera.
  static QuickLockEstimate detectQuickLock(
    Uint8List yPlane,
    int width,
    int height, {
    double minBlurVariance = 35.0,
  }) {
    if (width <= 0 || height <= 0 || yPlane.length < width * height) {
      return const QuickLockEstimate(
        markersDetected: 0,
        isSharp: false,
        blurVariance: 0,
        markerCenters: [],
      );
    }

    final step = math.max(1, width ~/ 320);
    final dw = math.max(1, width ~/ step);
    final dh = math.max(1, height ~/ step);
    final down = Uint8List(dw * dh);
    var outIdx = 0;
    for (var y = 0; y < dh; y++) {
      final srcRow = y * step * width;
      for (var x = 0; x < dw; x++) {
        down[outIdx++] = yPlane[srcRow + x * step];
      }
    }

    final blurVar = computeLaplacianVariance(down, dw, dh);
    final markers = _detectArucoMarkers(down, dw, dh);
    final byId = <int, _DetectedMarker>{for (final m in markers) m.id: m};
    final ordered = <({double x, double y})>[];
    for (final id in const [0, 1, 2, 3]) {
      final m = byId[id];
      if (m != null) {
        ordered.add((x: m.center.x * step, y: m.center.y * step));
      }
    }

    return QuickLockEstimate(
      markersDetected: ordered.length,
      isSharp: blurVar >= minBlurVariance,
      blurVariance: blurVar,
      markerCenters: ordered,
    );
  }

  static QrPayload? _decodeQrFromWarped({
    required Uint8List warped,
    required Uint8List normalized,
    required int warpW,
    required int warpH,
    required NormalizedRect qrRegion,
    required Uint8List srcGray,
    required int srcW,
    required int srcH,
    required List<double> hDstToSrc,
  }) {
    final expandX = qrRegion.w * 0.03;
    final expandY = qrRegion.h * 0.03;
    final x0 = ((qrRegion.x - expandX) * warpW).floor().clamp(0, warpW - 1);
    final y0 = ((qrRegion.y - expandY) * warpH).floor().clamp(0, warpH - 1);
    final x1 = ((qrRegion.x + qrRegion.w + expandX) * warpW)
        .ceil()
        .clamp(0, warpW - 1);
    final y1 = ((qrRegion.y + qrRegion.h + expandY) * warpH)
        .ceil()
        .clamp(0, warpH - 1);

    final cropW = x1 - x0 + 1;
    final cropH = y1 - y0 + 1;
    if (cropW < 16 || cropH < 16) return null;

    final scale = cropW < 180 ? 2 : 1;
    const quietPad = 24;

    Uint8List extractCrop(Uint8List plane) {
      final crop = Uint8List(cropW * cropH);
      for (var y = 0; y < cropH; y++) {
        final srcRow = (y0 + y) * warpW + x0;
        final dstRow = y * cropW;
        for (var x = 0; x < cropW; x++) {
          crop[dstRow + x] = plane[srcRow + x];
        }
      }
      return crop;
    }

    Uint8List smooth3x3(Uint8List src) {
      final out = Uint8List(cropW * cropH);
      for (var y = 0; y < cropH; y++) {
        final ym = math.max(0, y - 1);
        final yp = math.min(cropH - 1, y + 1);
        for (var x = 0; x < cropW; x++) {
          final xm = math.max(0, x - 1);
          final xp = math.min(cropW - 1, x + 1);
          final c = src[y * cropW + x];
          final cross = src[ym * cropW + x] +
              src[yp * cropW + x] +
              src[y * cropW + xm] +
              src[y * cropW + xp];
          final diag = src[ym * cropW + xm] +
              src[ym * cropW + xp] +
              src[yp * cropW + xm] +
              src[yp * cropW + xp];
          out[y * cropW + x] = ((c * 4 + cross + diag) / 12.0).round().clamp(0, 255);
        }
      }
      return out;
    }

    RGBLuminanceSource buildSource(Uint8List crop, int factor) {
      final innerW = cropW * factor;
      final innerH = cropH * factor;
      final outW = innerW + quietPad * 2;
      final outH = innerH + quietPad * 2;
      final pixels = Int32List(outW * outH);
      pixels.fillRange(0, pixels.length, 0xFFFFFFFF);

      if (factor <= 1) {
        for (var y = 0; y < innerH; y++) {
          final srcRow = y * cropW;
          final dstRow = (y + quietPad) * outW + quietPad;
          for (var x = 0; x < innerW; x++) {
            final v = crop[srcRow + x];
            pixels[dstRow + x] = (0xFF << 24) | (v << 16) | (v << 8) | v;
          }
        }
      } else {
        for (var y = 0; y < innerH; y++) {
          final sy = (y / factor).clamp(0.0, (cropH - 1).toDouble());
          final sy0 = sy.floor();
          final sy1 = math.min(cropH - 1, sy0 + 1);
          final fy = sy - sy0;
          final row0 = sy0 * cropW;
          final row1 = sy1 * cropW;
          final dstRow = (y + quietPad) * outW + quietPad;
          for (var x = 0; x < innerW; x++) {
            final sx = (x / factor).clamp(0.0, (cropW - 1).toDouble());
            final sx0 = sx.floor();
            final sx1 = math.min(cropW - 1, sx0 + 1);
            final fx = sx - sx0;
            final v00 = crop[row0 + sx0];
            final v10 = crop[row0 + sx1];
            final v01 = crop[row1 + sx0];
            final v11 = crop[row1 + sx1];
            final top = v00 + (v10 - v00) * fx;
            final bot = v01 + (v11 - v01) * fx;
            final v = (top + (bot - top) * fy).round().clamp(0, 255);
            pixels[dstRow + x] = (0xFF << 24) | (v << 16) | (v << 8) | v;
          }
        }
      }
      return RGBLuminanceSource(outW, outH, pixels);
    }

    final warpedCrop = extractCrop(warped);
    final normCrop = extractCrop(normalized);
    final warpedSmooth = smooth3x3(warpedCrop);
    final normSmooth = smooth3x3(normCrop);

    final hints = DecodeHints()..put(DecodeHintType.tryHarder);
    final reader = QRCodeReader();

    final attempts = [
      (warpedCrop, scale, true),
      (normCrop, scale, true),
      (normCrop, scale, false),
      (warpedCrop, 1, true),
      (normSmooth, scale, true),
      (normSmooth, scale, false),
      (warpedSmooth, scale, true),
    ];

    for (final (crop, factor, useHybrid) in attempts) {
      try {
        final source = buildSource(crop, factor);
        final binarizer = useHybrid
            ? HybridBinarizer(source)
            : GlobalHistogramBinarizer(source);
        final result = reader.decode(BinaryBitmap(binarizer), hints: hints);
        final parsed = QrPayloadCodec.tryDecode(result.text);
        if (parsed != null) return parsed;
      } catch (_) {
        // Tenta próxima estratégia de binarização/plano.
      }
    }

    // Fallback final: warp homográfico direto em alta resolução apenas do QR
    // (evita perder nitidez em cartões compactos/4-por-A4 sem alterar warpPxPerMm do OMR).
    const hiSize = 220;
    final rx0 = (qrRegion.x - expandX) * (warpW - 1);
    final ry0 = (qrRegion.y - expandY) * (warpH - 1);
    final rx1 = (qrRegion.x + qrRegion.w + expandX) * (warpW - 1);
    final ry1 = (qrRegion.y + qrRegion.h + expandY) * (warpH - 1);
    final spanX = rx1 - rx0;
    final spanY = ry1 - ry0;
    if (spanX > 4.0 && spanY > 4.0 && srcW >= 2 && srcH >= 2) {
      final hiCrop = Uint8List(hiSize * hiSize);
      for (var oy = 0; oy < hiSize; oy++) {
        final cy = ry0 + (oy / (hiSize - 1)) * spanY;
        final dstRow = oy * hiSize;
        for (var ox = 0; ox < hiSize; ox++) {
          final cx = rx0 + (ox / (hiSize - 1)) * spanX;
          final p = _projectPoint(hDstToSrc, cx, cy);
          final sx0 = p.x.floor().clamp(0, srcW - 2);
          final sy0 = p.y.floor().clamp(0, srcH - 2);
          final fx = (p.x - sx0).clamp(0.0, 1.0);
          final fy = (p.y - sy0).clamp(0.0, 1.0);
          final i00 = sy0 * srcW + sx0;
          final v00 = srcGray[i00];
          final v10 = srcGray[i00 + 1];
          final v01 = srcGray[i00 + srcW];
          final v11 = srcGray[i00 + srcW + 1];
          final top = v00 + (v10 - v00) * fx;
          final bot = v01 + (v11 - v01) * fx;
          hiCrop[dstRow + ox] = (top + (bot - top) * fy).round().clamp(0, 255);
        }
      }

      final hiSmooth = Uint8List(hiSize * hiSize);
      for (var y = 0; y < hiSize; y++) {
        final ym = math.max(0, y - 1);
        final yp = math.min(hiSize - 1, y + 1);
        for (var x = 0; x < hiSize; x++) {
          final xm = math.max(0, x - 1);
          final xp = math.min(hiSize - 1, x + 1);
          final c = hiCrop[y * hiSize + x];
          final cross = hiCrop[ym * hiSize + x] +
              hiCrop[yp * hiSize + x] +
              hiCrop[y * hiSize + xm] +
              hiCrop[y * hiSize + xp];
          final diag = hiCrop[ym * hiSize + xm] +
              hiCrop[ym * hiSize + xp] +
              hiCrop[yp * hiSize + xm] +
              hiCrop[yp * hiSize + xp];
          hiSmooth[y * hiSize + x] =
              ((c * 4 + cross + diag) / 12.0).round().clamp(0, 255);
        }
      }

      RGBLuminanceSource buildHiSource(Uint8List grid) {
        const outSide = hiSize + quietPad * 2;
        final pixels = Int32List(outSide * outSide);
        pixels.fillRange(0, pixels.length, 0xFFFFFFFF);
        for (var y = 0; y < hiSize; y++) {
          final srcRow = y * hiSize;
          final dstRow = (y + quietPad) * outSide + quietPad;
          for (var x = 0; x < hiSize; x++) {
            final v = grid[srcRow + x];
            pixels[dstRow + x] = (0xFF << 24) | (v << 16) | (v << 8) | v;
          }
        }
        return RGBLuminanceSource(outSide, outSide, pixels);
      }

      for (final (grid, useHybrid) in [
        (hiCrop, true),
        (hiCrop, false),
        (hiSmooth, true),
        (hiSmooth, false),
      ]) {
        try {
          final source = buildHiSource(grid);
          final binarizer = useHybrid
              ? HybridBinarizer(source)
              : GlobalHistogramBinarizer(source);
          final result = reader.decode(BinaryBitmap(binarizer), hints: hints);
          final parsed = QrPayloadCodec.tryDecode(result.text);
          if (parsed != null) return parsed;
        } catch (_) {
          // Tenta próxima binarização do recorte em alta resolução.
        }
      }
    }

    return null;
  }

  static Uint8List _encodeWarpedJpeg(
    Uint8List warped,
    int width,
    int height, {
    int quality = 70,
  }) {
    final out = img.Image(width: width, height: height, numChannels: 1);
    for (var y = 0; y < height; y++) {
      final rowOffset = y * width;
      for (var x = 0; x < width; x++) {
        final v = warped[rowOffset + x];
        out.setPixelR(x, y, v);
      }
    }
    var bytes = Uint8List.fromList(img.encodeJpg(out, quality: quality));
    if (bytes.lengthInBytes > 115 * 1024) {
      bytes = Uint8List.fromList(img.encodeJpg(out, quality: 52));
    }
    return bytes;
  }

  @override
  Future<OmrScanResult> simulateScan({
    required Exam exam,
    required TemplateSpec spec,
    required List<AnswerKeyItem> answerKey,
    required Student targetStudent,
    required SimulatedScanScenario scenario,
    bool scanAsTeacherKey = false,
    double tMarkThreshold = 0.28,
  }) async {
    final rng = math.Random(
      targetStudent.rollNumber * 37 + DateTime.now().millisecond,
    );

    final filled = <int, List<String>>{};
    final faintSet = <int>{};
    final allQuestionNums = <int>[];
    final optsByQ = <int, List<String>>{};

    for (final sec in spec.sections) {
      if (!sec.isObjective) continue;
      final start = sec.startQuestionNumber ?? 1;
      final count = sec.questionCount ?? 0;
      final opts = sec.options ?? const ['A', 'B', 'C', 'D', 'E'];
      for (var i = 0; i < count; i++) {
        final q = start + i;
        allQuestionNums.add(q);
        optsByQ[q] = opts;
      }
    }

    final keyByQ = {
      for (final k in answerKey.where((e) => e.paperSet == 'A'))
        k.questionNumber: k,
    };
    final conflictQ = allQuestionNums.length >= 3
        ? allQuestionNums[2]
        : (allQuestionNums.isNotEmpty ? allQuestionNums.first : null);

    for (final q in allQuestionNums) {
      final opts = optsByQ[q]!;
      final correct = keyByQ[q]?.correctOptions.firstOrNull ?? opts.first;
      if (scanAsTeacherKey) {
        filled[q] = [opts[rng.nextInt(opts.length)]];
      } else if (scenario == SimulatedScanScenario.doubleMark && q == conflictQ) {
        final other = opts.firstWhere((o) => o != correct, orElse: () => opts.last);
        filled[q] = [correct, other];
      } else if (scenario == SimulatedScanScenario.ambiguousPencil &&
          q == conflictQ) {
        filled[q] = [correct];
        faintSet.add(q);
      } else {
        final roll = rng.nextDouble();
        if (roll < 0.72) {
          filled[q] = [correct];
        } else if (roll < 0.94) {
          filled[q] = [
            opts.firstWhere((o) => o != correct, orElse: () => opts.first),
          ];
        } else {
          filled[q] = [];
        }
      }
    }

    int? discInt;
    double? discDec;
    if (spec.hasDiscursiveSection && !scanAsTeacherKey) {
      final sec = spec.sections.firstWhere(
        (s) => s.type == SectionType.discursiveScore,
      );
      final maxInt = sec.discursiveConfig?.integerMax ?? 3;
      discInt = rng.nextInt(maxInt + 1);
      discDec = discInt == maxInt ? 0.0 : (rng.nextBool() ? 0.5 : 0.0);
    }

    final qrRaw = QrPayloadCodec.encode(
      examId8: exam.examCode8,
      tplHash6: exam.tplHash6,
      paperSet: exam.paperSets.first,
      studentRef: spec.studentId.mode == StudentIdMode.qrPreprinted
          ? targetStudent.studentRef
          : '',
    );

    final syntheticImage = SyntheticSheetRenderer.render(
      spec: spec,
      filledAnswers: filled,
      faintQuestionNumbers: faintSet,
      rollDigitsValue: spec.studentId.mode == StudentIdMode.rollBubbles
          ? targetStudent.rollLabel
          : null,
      discursiveInteger: discInt,
      discursiveDecimal: discDec,
      qrPayloadRaw: qrRaw,
      rotationDegrees: scenario == SimulatedScanScenario.rotated180 ? 180 : 0,
      diagonalShadowStrength:
          scenario == SimulatedScanScenario.diagonalShadow ? 0.45 : 0.0,
      faintMarkGray: 196,
    );

    final res = processImage(
      image: syntheticImage,
      spec: spec,
      tMarkThreshold: tMarkThreshold,
    );

    return OmrScanResult(
      qrPayload: res.qrPayload ?? QrPayloadCodec.tryDecode(qrRaw),
      detectedRoll: res.detectedRoll,
      answers: res.answers,
      discursiveScore: res.discursiveScore,
      processingTimeMs: res.processingTimeMs,
      blurVariance: res.blurVariance,
      markersDetected: res.markersDetected,
      isDuplicateHint: scenario == SimulatedScanScenario.duplicateStudent,
      rectifiedImageJpeg: res.rectifiedImageJpeg,
    );
  }

  /// Converte imagem RGB para luminância em `Uint8List` (`0..255`).
  static Uint8List _toGrayscale(img.Image image) {
    final w = image.width;
    final h = image.height;
    final out = Uint8List(w * h);
    var idx = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final px = image.getPixel(x, y);
        out[idx++] =
            (0.299 * px.r + 0.587 * px.g + 0.114 * px.b).round().clamp(0, 255);
      }
    }
    return out;
  }

  /// Variância do filtro Laplaciano 3×3 (passo 2 para alta velocidade).
  static double computeLaplacianVariance(Uint8List gray, int w, int h) {
    var sum = 0.0;
    var sumSq = 0.0;
    var count = 0;
    for (var y = 2; y < h - 2; y += 2) {
      final row = y * w;
      for (var x = 2; x < w - 2; x += 2) {
        final i = row + x;
        final lap = (gray[i - w] +
                gray[i + w] +
                gray[i - 1] +
                gray[i + 1] -
                4 * gray[i])
            .toDouble();
        sum += lap;
        sumSq += lap * lap;
        count++;
      }
    }
    if (count == 0) return 0.0;
    final mean = sum / count;
    return math.max(0.0, (sumSq / count) - mean * mean);
  }

  /// Constrói imagem integral `(w+1) × (h+1)` de `gray` usando `Uint32List`
  /// (compatível com Android, iOS, Web JS e Wasm; suporta até ~16 MP).
  static Uint32List _integralImage(Uint8List gray, int w, int h) {
    final iw = w + 1;
    final integral = Uint32List(iw * (h + 1));
    for (var y = 0; y < h; y++) {
      var rowSum = 0;
      final gRow = y * w;
      final iRow = (y + 1) * iw;
      final prevRow = y * iw;
      for (var x = 0; x < w; x++) {
        rowSum += gray[gRow + x];
        integral[iRow + x + 1] = integral[prevRow + x + 1] + rowSum;
      }
    }
    return integral;
  }

  /// Limiarização adaptativa local por imagem integral (`1` = escuro, `0` = claro).
  static Uint8List _adaptiveThreshold(Uint8List gray, int w, int h) {
    final integral = _integralImage(gray, w, h);
    final iw = w + 1;
    final halfWin = math.max(8, (math.min(w, h) / 20).round());
    const c = 18.0;
    final bin = Uint8List(w * h);

    for (var y = 0; y < h; y++) {
      final y0 = math.max(0, y - halfWin);
      final y1 = math.min(h - 1, y + halfWin);
      final r0 = y0 * iw;
      final r1 = (y1 + 1) * iw;
      final gRow = y * w;
      for (var x = 0; x < w; x++) {
        final x0 = math.max(0, x - halfWin);
        final x1 = math.min(w - 1, x + halfWin);
        final area = (x1 - x0 + 1) * (y1 - y0 + 1);
        final sum = integral[r1 + x1 + 1] -
            integral[r0 + x1 + 1] -
            integral[r1 + x0] +
            integral[r0 + x0];
        final mean = sum / area;
        bin[gRow + x] = gray[gRow + x] < (mean - c) ? 1 : 0;
      }
    }
    return bin;
  }

  /// Detecta os 4 marcadores ArUco `DICT_4X4_50` (IDs 0..3) na imagem em escala de cinza.
  static List<_DetectedMarker> _detectArucoMarkers(Uint8List gray, int w, int h) {
    final bin = _adaptiveThreshold(gray, w, h);
    final visited = Uint8List(w * h);
    final totalArea = w * h;
    final minArea = (totalArea * 0.0005).round();
    final maxArea = (totalArea * 0.09).round();

    final found = <_DetectedMarker>[];
    final queue = Queue<int>();

    for (var y = 1; y < h - 1; y++) {
      final row = y * w;
      for (var x = 1; x < w - 1; x++) {
        final start = row + x;
        if (bin[start] == 0 || visited[start] == 1) continue;

        visited[start] = 1;
        queue.add(start);

        var count = 0;
        var minX = x, maxX = x, minY = y, maxY = y;
        final boundary = <int>[];

        while (queue.isNotEmpty) {
          final idx = queue.removeFirst();
          final cy = idx ~/ w;
          final cx = idx - cy * w;
          count++;
          if (cx < minX) minX = cx;
          if (cx > maxX) maxX = cx;
          if (cy < minY) minY = cy;
          if (cy > maxY) maxY = cy;

          var isEdge = false;
          // 4-vizinhança.
          if (cx > 0) {
            final n = idx - 1;
            if (bin[n] == 1) {
              if (visited[n] == 0) {
                visited[n] = 1;
                queue.add(n);
              }
            } else {
              isEdge = true;
            }
          }
          if (cx < w - 1) {
            final n = idx + 1;
            if (bin[n] == 1) {
              if (visited[n] == 0) {
                visited[n] = 1;
                queue.add(n);
              }
            } else {
              isEdge = true;
            }
          }
          if (cy > 0) {
            final n = idx - w;
            if (bin[n] == 1) {
              if (visited[n] == 0) {
                visited[n] = 1;
                queue.add(n);
              }
            } else {
              isEdge = true;
            }
          }
          if (cy < h - 1) {
            final n = idx + w;
            if (bin[n] == 1) {
              if (visited[n] == 0) {
                visited[n] = 1;
                queue.add(n);
              }
            } else {
              isEdge = true;
            }
          }

          if (isEdge) boundary.add(idx);
        }

        if (count < minArea || count > maxArea) continue;
        final bw = maxX - minX + 1;
        final bh = maxY - minY + 1;
        if (bw < 14 || bh < 14) continue;
        final aspect = bw / bh;
        if (aspect < 0.5 || aspect > 2.0) continue;

        // Extrai os 4 cantos extremos do quadrilátero (TL, TR, BR, BL).
        var minSum = 1 << 30;
        var maxSum = -(1 << 30);
        var minDiff = 1 << 30;
        var maxDiff = -(1 << 30);
        _Point2D tl = _Point2D(minX.toDouble(), minY.toDouble());
        _Point2D tr = _Point2D(maxX.toDouble(), minY.toDouble());
        _Point2D br = _Point2D(maxX.toDouble(), maxY.toDouble());
        _Point2D bl = _Point2D(minX.toDouble(), maxY.toDouble());

        for (final bIdx in boundary) {
          final py = bIdx ~/ w;
          final px = bIdx - py * w;
          final s = px + py;
          final d = px - py;
          if (s < minSum) {
            minSum = s;
            tl = _Point2D(px.toDouble(), py.toDouble());
          }
          if (s > maxSum) {
            maxSum = s;
            br = _Point2D(px.toDouble(), py.toDouble());
          }
          if (d > maxDiff) {
            maxDiff = d;
            tr = _Point2D(px.toDouble(), py.toDouble());
          }
          if (d < minDiff) {
            minDiff = d;
            bl = _Point2D(px.toDouble(), py.toDouble());
          }
        }

        // Projeta os 4 cantos para uma grade 6×6 e valida via ArucoRenderer.
        final hom = _solveHomography(
          const [
            _Point2D(0, 0),
            _Point2D(6, 0),
            _Point2D(6, 6),
            _Point2D(0, 6),
          ],
          [tl, tr, br, bl],
        );

        final grid = List.generate(6, (_) => List.filled(6, 0));
        for (var r = 0; r < 6; r++) {
          for (var c = 0; c < 6; c++) {
            var darkVotes = 0;
            const offsets = [0.35, 0.5, 0.65];
            for (final oy in offsets) {
              for (final ox in offsets) {
                final src = _projectPoint(hom, c + ox, r + oy);
                final sx = src.x.round().clamp(0, w - 1);
                final sy = src.y.round().clamp(0, h - 1);
                if (bin[sy * w + sx] == 1) darkVotes++;
              }
            }
            grid[r][c] = darkVotes >= 5 ? 1 : 0;
          }
        }

        final match = ArucoRenderer.identifyMarker(grid, maxCorrectionBits: 1);
        if (match != null) {
          final center = _Point2D(
            (tl.x + tr.x + br.x + bl.x) / 4.0,
            (tl.y + tr.y + br.y + bl.y) / 4.0,
          );
          found.add(_DetectedMarker(id: match.id, center: center));
        }
      }
    }

    return found;
  }

  /// Resolve homografia 3×3 mapeando 4 pontos `src` -> `dst` via eliminação Gaussiana.
  static List<double> _solveHomography(
    List<_Point2D> src,
    List<_Point2D> dst,
  ) {
    final a = List.generate(8, (_) => List<double>.filled(9, 0.0));
    for (var i = 0; i < 4; i++) {
      final sx = src[i].x, sy = src[i].y;
      final dx = dst[i].x, dy = dst[i].y;
      final r1 = i * 2;
      a[r1][0] = sx;
      a[r1][1] = sy;
      a[r1][2] = 1;
      a[r1][6] = -dx * sx;
      a[r1][7] = -dx * sy;
      a[r1][8] = dx;

      final r2 = r1 + 1;
      a[r2][3] = sx;
      a[r2][4] = sy;
      a[r2][5] = 1;
      a[r2][6] = -dy * sx;
      a[r2][7] = -dy * sy;
      a[r2][8] = dy;
    }

    for (var col = 0; col < 8; col++) {
      var pivot = col;
      for (var row = col + 1; row < 8; row++) {
        if (a[row][col].abs() > a[pivot][col].abs()) pivot = row;
      }
      final tmp = a[col];
      a[col] = a[pivot];
      a[pivot] = tmp;

      final div = a[col][col];
      if (div.abs() < 1e-12) continue;
      for (var k = col; k < 9; k++) {
        a[col][k] /= div;
      }
      for (var row = 0; row < 8; row++) {
        if (row == col) continue;
        final factor = a[row][col];
        for (var k = col; k < 9; k++) {
          a[row][k] -= factor * a[col][k];
        }
      }
    }

    return [
      a[0][8], a[1][8], a[2][8],
      a[3][8], a[4][8], a[5][8],
      a[6][8], a[7][8], 1.0,
    ];
  }

  static _Point2D _projectPoint(List<double> h, double x, double y) {
    final denom = h[6] * x + h[7] * y + h[8];
    final safeDenom = denom.abs() < 1e-9 ? 1e-9 : denom;
    return _Point2D(
      (h[0] * x + h[1] * y + h[2]) / safeDenom,
      (h[3] * x + h[4] * y + h[5]) / safeDenom,
    );
  }

  /// Warp bilinear do cartão retificado.
  static Uint8List _warpGrayscale(
    Uint8List src,
    int sw,
    int sh,
    List<double> hDstToSrc,
    int dw,
    int dh,
  ) {
    final out = Uint8List(dw * dh);
    for (var y = 0; y < dh; y++) {
      final row = y * dw;
      for (var x = 0; x < dw; x++) {
        final p = _projectPoint(hDstToSrc, x.toDouble(), y.toDouble());
        final x0 = p.x.floor().clamp(0, sw - 2);
        final y0 = p.y.floor().clamp(0, sh - 2);
        final fx = (p.x - x0).clamp(0.0, 1.0);
        final fy = (p.y - y0).clamp(0.0, 1.0);
        final i00 = y0 * sw + x0;
        final v00 = src[i00];
        final v10 = src[i00 + 1];
        final v01 = src[i00 + sw];
        final v11 = src[i00 + sw + 1];
        final top = v00 + (v10 - v00) * fx;
        final bot = v01 + (v11 - v01) * fx;
        out[row + x] = (top + (bot - top) * fy).round().clamp(0, 255);
      }
    }
    return out;
  }

  /// Remove gradiente de sombra usando estimativa de fundo em 2 passagens
  /// com máscara de papel (`gray >= bg0 * 0.88`), evitando que traços e bolhas
  /// vizinhas distorçam a luminância de marcações fracas em layouts densos.
  static Uint8List _normalizeIllumination(
    Uint8List gray,
    int w,
    int h,
    int radius,
  ) {
    final integral = _integralImage(gray, w, h);
    final iw = w + 1;
    final paperSum = Uint32List(iw * (h + 1));
    final paperCnt = Uint32List(iw * (h + 1));
    final bg0Map = Uint8List(w * h);

    // Passagem 1: média local inicial + integral apenas de pixels de papel.
    for (var y = 0; y < h; y++) {
      final y0 = math.max(0, y - radius);
      final y1 = math.min(h - 1, y + radius);
      final r0 = y0 * iw;
      final r1 = (y1 + 1) * iw;
      final row = y * w;
      final intRow = (y + 1) * iw;
      final prevRow = y * iw;
      var rowSum = 0;
      var rowCnt = 0;

      for (var x = 0; x < w; x++) {
        final x0 = math.max(0, x - radius);
        final x1 = math.min(w - 1, x + radius);
        final area = (x1 - x0 + 1) * (y1 - y0 + 1);
        final bg0 = (integral[r1 + x1 + 1] -
                integral[r0 + x1 + 1] -
                integral[r1 + x0] +
                integral[r0 + x0]) /
            area;
        final idx = row + x;
        bg0Map[idx] = bg0.round().clamp(1, 255);
        final px = gray[idx];
        if (px >= bg0 * 0.88) {
          rowSum += px;
          rowCnt++;
        }
        paperSum[intRow + x + 1] = paperSum[prevRow + x + 1] + rowSum;
        paperCnt[intRow + x + 1] = paperCnt[prevRow + x + 1] + rowCnt;
      }
    }

    // Passagem 2: normalização pela média local exclusiva do papel.
    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      final y0 = math.max(0, y - radius);
      final y1 = math.min(h - 1, y + radius);
      final r0 = y0 * iw;
      final r1 = (y1 + 1) * iw;
      final row = y * w;
      for (var x = 0; x < w; x++) {
        final x0 = math.max(0, x - radius);
        final x1 = math.min(w - 1, x + radius);
        final cnt = paperCnt[r1 + x1 + 1] -
            paperCnt[r0 + x1 + 1] -
            paperCnt[r1 + x0] +
            paperCnt[r0 + x0];
        final idx = row + x;
        final double paperBg;
        if (cnt > 0) {
          final sum = paperSum[r1 + x1 + 1] -
              paperSum[r0 + x1 + 1] -
              paperSum[r1 + x0] +
              paperSum[r0 + x0];
          paperBg = sum / cnt;
        } else {
          paperBg = bg0Map[idx].toDouble();
        }
        final norm = (gray[idx] / math.max(paperBg, 1.0)) * 255.0;
        out[idx] = norm.round().clamp(0, 255);
      }
    }
    return out;
  }

  /// Amostra escuridão combinada (`0.65 * darkness + 0.35 * darkRatio`) dentro do disco `r`.
  static double _sampleDiskDarkness(
    Uint8List norm,
    int w,
    int h,
    double cx,
    double cy,
    double r,
  ) {
    final r2 = r * r;
    final x0 = math.max(0, (cx - r).floor());
    final x1 = math.min(w - 1, (cx + r).ceil());
    final y0 = math.max(0, (cy - r).floor());
    final y1 = math.min(h - 1, (cy + r).ceil());

    var sum = 0.0;
    var darkCount = 0;
    var total = 0;
    for (var y = y0; y <= y1; y++) {
      final dy = y - cy;
      final row = y * w;
      for (var x = x0; x <= x1; x++) {
        final dx = x - cx;
        if (dx * dx + dy * dy <= r2) {
          final v = norm[row + x];
          sum += v;
          if (v < 165) darkCount++;
          total++;
        }
      }
    }
    if (total == 0) return 0.0;
    final darkness = 1.0 - (sum / total) / 255.0;
    final darkRatio = darkCount / total;
    return 0.65 * darkness + 0.35 * darkRatio;
  }
}
