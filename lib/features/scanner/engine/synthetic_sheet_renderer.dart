import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';

import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import '../../templates/domain/layout_calculator.dart';
import '../../templates/pdf/aruco_renderer.dart';

/// Renderizador de cartões-resposta sintéticos em `img.Image` com perturbações
/// físicas controladas (rotação, inclinação de perspectiva, sombra diagonal,
/// escala e blur) para testes CV e demonstração real do `VisionOmrEngine`.
class SyntheticSheetRenderer {
  const SyntheticSheetRenderer._();

  static img.Image render({
    required TemplateSpec spec,
    required Map<int, List<String>> filledAnswers,
    Set<int> faintQuestionNumbers = const {},
    String? rollDigitsValue,
    int? discursiveInteger,
    double? discursiveDecimal,
    String? qrPayloadRaw,
    double pxPerMm = 6.0,
    double scaleFactor = 1.0,
    int rotationDegrees = 0,
    double perspectiveTilt = 0.0,
    double diagonalShadowStrength = 0.0,
    int blurRadius = 0,
    int markGray = 28,
    int faintMarkGray = 192,
  }) {
    final layout = LayoutCalculator.calculate(spec);
    final effScale = pxPerMm * scaleFactor;
    final outerPadMm = 8.0;
    final cardW = ((layout.cardWidthMm + outerPadMm * 2) * effScale).round();
    final cardH = ((layout.cardHeightMm + outerPadMm * 2) * effScale).round();

    // Fundo branco suave simulando sulfite real.
    final canvas = img.Image(width: cardW, height: cardH);
    img.fill(canvas, color: img.ColorRgb8(248, 248, 246));

    double toX(double mm) => (mm + outerPadMm) * effScale;
    double toY(double mm) => (mm + outerPadMm) * effScale;

    // 4 marcadores ArUco oficiais DICT_4X4_50 (IDs 0..3).
    final fSize = layout.effectiveFiducialSizeMm;
    final halfF = fSize / 2.0;
    _drawAruco(canvas, spec.fiducials.topLeftId, toX(layout.tlCenterX - halfF),
        toY(layout.tlCenterY - halfF), fSize * effScale);
    _drawAruco(canvas, spec.fiducials.topRightId, toX(layout.trCenterX - halfF),
        toY(layout.trCenterY - halfF), fSize * effScale);
    _drawAruco(canvas, spec.fiducials.bottomRightId,
        toX(layout.brCenterX - halfF), toY(layout.brCenterY - halfF),
        fSize * effScale);
    _drawAruco(canvas, spec.fiducials.bottomLeftId,
        toX(layout.blCenterX - halfF), toY(layout.blCenterY - halfF),
        fSize * effScale);

    if (spec.header.isSchoolTable && layout.tableRectMm != null) {
      _drawSchoolTableBackdrop(canvas, layout, toX, toY, effScale);
    } else {
      // Moldura leve do cabeçalho (não invade quiet zone ArUco).
      _drawRectOutline(
        canvas,
        toX(layout.headerRectMm.x).round(),
        toY(layout.headerRectMm.y).round(),
        toX(layout.headerRectMm.right).round(),
        toY(layout.headerRectMm.bottom).round(),
        img.ColorRgb8(150, 158, 170),
      );
    }

    // QR Code real desenhado após a moldura do cabeçalho com quiet zone branca.
    if (spec.qr.enabled && qrPayloadRaw != null && qrPayloadRaw.isNotEmpty) {
      _drawQrCode(
        canvas,
        data: qrPayloadRaw,
        left: toX(layout.qrRectMm.x),
        top: toY(layout.qrRectMm.y),
        width: layout.qrRectMm.w * effScale,
        height: layout.qrRectMm.h * effScale,
      );
    }

    // Bolhas de matrícula (roll_bubbles).
    if (rollDigitsValue != null && layout.rollColumns.isNotEmpty) {
      final padded = rollDigitsValue.padLeft(layout.rollColumns.length, '0');
      for (var d = 0; d < layout.rollColumns.length; d++) {
        final col = layout.rollColumns[d];
        final digitChar = padded[d];
        for (final b in col.bubbles) {
          _drawBubble(
            canvas,
            cx: toX(b.cxMm),
            cy: toY(b.cyMm),
            r: b.radiusMm * effScale,
            filled: b.value == digitChar,
            fillGray: markGray,
          );
        }
      }
    } else {
      for (final col in layout.rollColumns) {
        for (final b in col.bubbles) {
          _drawBubble(
            canvas,
            cx: toX(b.cxMm),
            cy: toY(b.cyMm),
            r: b.radiusMm * effScale,
            filled: false,
            fillGray: markGray,
          );
        }
      }
    }

    // Questões objetivas (mcq / true_false).
    for (final row in layout.questionRows) {
      final selected = filledAnswers[row.questionNumber] ?? const <String>[];
      final isFaint = faintQuestionNumbers.contains(row.questionNumber);
      for (final b in row.bubbles) {
        final isFilled = selected.contains(b.value);
        _drawBubble(
          canvas,
          cx: toX(b.cxMm),
          cy: toY(b.cyMm),
          r: b.radiusMm * effScale,
          filled: isFilled,
          fillGray: isFaint ? faintMarkGray : markGray,
          drawInteriorHint: spec.header.isSchoolTable && !isFilled,
        );
      }
    }

    // Blocos de nota discursiva.
    for (final disc in layout.discursiveBlocks) {
      for (final b in disc.integerBubbles) {
        _drawBubble(
          canvas,
          cx: toX(b.cxMm),
          cy: toY(b.cyMm),
          r: b.radiusMm * effScale,
          filled: discursiveInteger != null && b.value == '$discursiveInteger',
          fillGray: markGray,
        );
      }
      for (final b in disc.decimalBubbles) {
        final decStr = discursiveDecimal != null
            ? '.${(discursiveDecimal * 10).round()}'
            : null;
        _drawBubble(
          canvas,
          cx: toX(b.cxMm),
          cy: toY(b.cyMm),
          r: b.radiusMm * effScale,
          filled: decStr != null && b.value == decStr,
          fillGray: markGray,
        );
      }
    }

    img.Image out = canvas;

    // Inclinação de perspectiva suave (trapezoidal) mantendo os 4 cantos visíveis.
    if (perspectiveTilt > 0.001) {
      out = _applyPerspectiveTilt(out, perspectiveTilt);
    }

    // Sombra diagonal progressiva (simula mão/celular cobrindo metade do cartão).
    if (diagonalShadowStrength > 0.001) {
      _applyDiagonalShadow(out, diagonalShadowStrength);
    }

    // Rotação 90 / 180 / 270 graus.
    if (rotationDegrees != 0) {
      out = img.copyRotate(out, angle: rotationDegrees);
    }

    // Blur (simula foto tremida / fora de foco).
    if (blurRadius > 0) {
      out = img.gaussianBlur(out, radius: blurRadius);
    }

    return out;
  }

  /// Helper que converte um `Map<int, AnswerKeyItem>` em respostas de teste.
  static Map<int, List<String>> buildAnswersFromKey(
    List<AnswerKeyItem> keys, {
    int? doubleMarkQuestion,
    int? faintQuestion,
    List<String>? allOptions,
  }) {
    final map = <int, List<String>>{};
    for (final k in keys.where((e) => e.paperSet == 'A')) {
      final correct = k.correctOptions.firstOrNull ?? 'A';
      if (k.questionNumber == doubleMarkQuestion) {
        final opts = allOptions ?? const ['A', 'B', 'C', 'D', 'E'];
        final alt = opts.firstWhere((o) => o != correct, orElse: () => 'B');
        map[k.questionNumber] = [correct, alt];
      } else {
        map[k.questionNumber] = [correct];
      }
    }
    return map;
  }

  static void _drawAruco(
    img.Image canvas,
    int id,
    double left,
    double top,
    double sizePx,
  ) {
    final matrix = ArucoRenderer.matrixFor(id);
    final cell = sizePx / 6.0;
    final black = img.ColorRgb8(12, 12, 14);
    final white = img.ColorRgb8(255, 255, 255);

    img.fillRect(
      canvas,
      x1: left.floor() - 1,
      y1: top.floor() - 1,
      x2: (left + sizePx).ceil() + 1,
      y2: (top + sizePx).ceil() + 1,
      color: white,
    );

    for (var r = 0; r < 6; r++) {
      for (var c = 0; c < 6; c++) {
        if (matrix[r][c] == 1) {
          img.fillRect(
            canvas,
            x1: (left + c * cell).floor(),
            y1: (top + r * cell).floor(),
            x2: (left + (c + 1) * cell).ceil() - 1,
            y2: (top + (r + 1) * cell).ceil() - 1,
            color: black,
          );
        }
      }
    }
  }

  static void _drawBubble(
    img.Image canvas, {
    required double cx,
    required double cy,
    required double r,
    required bool filled,
    required int fillGray,
    bool drawInteriorHint = false,
  }) {
    final stroke = img.ColorRgb8(65, 72, 82);
    img.drawCircle(
      canvas,
      x: cx.round(),
      y: cy.round(),
      radius: r.round(),
      color: stroke,
    );
    if (filled) {
      img.fillCircle(
        canvas,
        x: cx.round(),
        y: cy.round(),
        radius: math.max(2, (r * 0.88).round()),
        color: img.ColorRgb8(fillGray, fillGray, fillGray),
      );
    } else if (drawInteriorHint) {
      // Simula traço leve da letra impressa no centro da bolha vazia.
      final glyphColor = img.ColorRgb8(115, 125, 140);
      final gr = math.max(1, (r * 0.24).round());
      img.fillRect(
        canvas,
        x1: cx.round() - gr,
        y1: cy.round() - gr,
        x2: cx.round() + gr,
        y2: cy.round() + gr,
        color: glyphColor,
      );
    }
  }

  static void _drawSchoolTableBackdrop(
    img.Image canvas,
    LayoutCalculationResult layout,
    double Function(double mm) toX,
    double Function(double mm) toY,
    double effScale,
  ) {
    final tbl = layout.tableRectMm!;
    final x1 = toX(tbl.x).round();
    final y1 = toY(tbl.y).round();
    final x2 = toX(tbl.right).round();
    final y2 = toY(tbl.bottom).round();

    final bannerBg = img.ColorRgb8(231, 238, 246);
    final zebraBg = img.ColorRgb8(244, 247, 251);
    final divider = img.ColorRgb8(185, 196, 210);
    final pillBlue = img.ColorRgb8(34, 85, 200);

    // Banner superior da disciplina.
    final bannerBottom = toY(tbl.y + layout.tableBannerHeightMm).round();
    img.fillRect(canvas, x1: x1, y1: y1, x2: x2, y2: bannerBottom, color: bannerBg);

    // Faixas alternadas (zebra).
    final rowsStartY = layout.contentTopMm + layout.tableSubHeaderHeightMm;
    for (var r = 0; r < layout.tableRowsPerColumn; r++) {
      if (r.isOdd) {
        final ry1 = toY(rowsStartY + r * layout.tableRowPitchMm).round();
        final ry2 = toY(rowsStartY + (r + 1) * layout.tableRowPitchMm).round();
        img.fillRect(canvas, x1: x1, y1: ry1, x2: x2, y2: ry2, color: zebraBg);
      }
    }

    // Linhas horizontais.
    img.drawLine(canvas, x1: x1, y1: bannerBottom, x2: x2, y2: bannerBottom, color: divider);
    final subHeaderBottom = toY(rowsStartY).round();
    img.drawLine(canvas, x1: x1, y1: subHeaderBottom, x2: x2, y2: subHeaderBottom, color: divider);
    for (var r = 1; r < layout.tableRowsPerColumn; r++) {
      final ry = toY(rowsStartY + r * layout.tableRowPitchMm).round();
      img.drawLine(canvas, x1: x1, y1: ry, x2: x2, y2: ry, color: divider);
    }

    // Linhas verticais das colunas e separador da coluna QUESTÃO.
    for (var i = 0; i < layout.sectionHeaders.length; i++) {
      final sh = layout.sectionHeaders[i];
      if (i > 0) {
        final cx = toX(sh.xMm).round();
        img.drawLine(canvas, x1: cx, y1: bannerBottom, x2: cx, y2: y2, color: divider);
      }
      final labelDivX = toX(sh.xMm + layout.tableLabelColWidthMm).round();
      img.drawLine(canvas, x1: labelDivX, y1: bannerBottom, x2: labelDivX, y2: y2, color: divider);
    }

    // Selos azuis dos números das questões.
    final pillW = 7.4 * effScale;
    final pillH = math.min(4.2, layout.tableRowPitchMm - 1.2) * effScale;
    for (final row in layout.questionRows) {
      final pcx = toX(row.labelXMm + layout.tableLabelColWidthMm / 2.0);
      final pcy = toY(row.labelYMm);
      img.fillRect(
        canvas,
        x1: (pcx - pillW / 2).round(),
        y1: (pcy - pillH / 2).round(),
        x2: (pcx + pillW / 2).round(),
        y2: (pcy + pillH / 2).round(),
        color: pillBlue,
      );
    }

    // Moldura externa da tabela.
    _drawRectOutline(canvas, x1, y1, x2, y2, divider);
  }

  static void _drawRectOutline(
    img.Image canvas,
    int x1,
    int y1,
    int x2,
    int y2,
    img.Color color,
  ) {
    img.drawRect(canvas, x1: x1, y1: y1, x2: x2, y2: y2, color: color);
  }

  static void _drawQrCode(
    img.Image canvas, {
    required String data,
    required double left,
    required double top,
    required double width,
    required double height,
  }) {
    final white = img.ColorRgb8(255, 255, 255);
    final dark = img.ColorRgb8(18, 22, 28);
    // Preenche fundo branco para garantir quiet zone limpa acima da moldura.
    img.fillRect(
      canvas,
      x1: left.floor(),
      y1: top.floor(),
      x2: (left + width).ceil(),
      y2: (top + height).ceil(),
      color: white,
    );

    final qr = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qr);
    final count = qrImage.moduleCount;
    const quietModules = 1;
    final boxSide = math.min(width, height);
    final modPx = boxSide / (count + quietModules * 2);
    final startX = left + (width - modPx * count) / 2.0;
    final startY = top + (height - modPx * count) / 2.0;

    for (var r = 0; r < count; r++) {
      for (var c = 0; c < count; c++) {
        if (qrImage.isDark(r, c)) {
          final x1 = (startX + c * modPx).round();
          final y1 = (startY + r * modPx).round();
          final x2 = math.max(x1, (startX + (c + 1) * modPx).round() - 1);
          final y2 = math.max(y1, (startY + (r + 1) * modPx).round() - 1);
          img.fillRect(
            canvas,
            x1: x1,
            y1: y1,
            x2: x2,
            y2: y2,
            color: dark,
          );
        }
      }
    }
  }

  static void _applyDiagonalShadow(img.Image canvas, double strength) {
    final w = canvas.width.toDouble();
    final h = canvas.height.toDouble();
    final clamped = strength.clamp(0.0, 0.7);
    for (var y = 0; y < canvas.height; y++) {
      final ny = y / h;
      for (var x = 0; x < canvas.width; x++) {
        final nx = x / w;
        final t = (nx * 0.65 + ny * 0.35).clamp(0.0, 1.0);
        // Sombra suave com transição forte cruzando a folha.
        final factor = 1.0 - clamped * t;
        final px = canvas.getPixel(x, y);
        px.r = (px.r * factor).round().clamp(0, 255);
        px.g = (px.g * factor).round().clamp(0, 255);
        px.b = (px.b * factor).round().clamp(0, 255);
      }
    }
  }

  /// Aplica uma distorção projetiva real (homografia 3×3) simulando câmera inclinada.
  static img.Image _applyPerspectiveTilt(img.Image src, double tilt) {
    final w = src.width.toDouble();
    final h = src.height.toDouble();
    final dst = img.Image(width: src.width, height: src.height);
    img.fill(dst, color: img.ColorRgb8(215, 220, 228)); // mesa clara ao fundo

    final insetX = (w * tilt * 0.55).clamp(4.0, w * 0.14);
    final insetY = (h * tilt * 0.18).clamp(2.0, h * 0.06);

    // Mapeia os 4 cantos do trapézio de destino -> cantos reais da imagem fonte.
    final dstQuad = [
      [insetX, insetY],
      [w - 1 - insetX, insetY],
      [w - 1, h - 1],
      [0.0, h - 1],
    ];
    final srcQuad = [
      [0.0, 0.0],
      [w - 1, 0.0],
      [w - 1, h - 1],
      [0.0, h - 1],
    ];
    final hom = _solveHomography8(dstQuad, srcQuad);

    for (var y = 0; y < src.height; y++) {
      for (var x = 0; x < src.width; x++) {
        final denom = hom[6] * x + hom[7] * y + hom[8];
        if (denom.abs() < 1e-9) continue;
        final sx = (hom[0] * x + hom[1] * y + hom[2]) / denom;
        final sy = (hom[3] * x + hom[4] * y + hom[5]) / denom;
        if (sx >= 0 && sx <= w - 1 && sy >= 0 && sy <= h - 1) {
          final p = src.getPixel(sx.round(), sy.round());
          dst.setPixelRgb(x, y, p.r, p.g, p.b);
        }
      }
    }
    return dst;
  }

  static List<double> _solveHomography8(
    List<List<double>> src,
    List<List<double>> dst,
  ) {
    final a = List.generate(8, (_) => List<double>.filled(9, 0.0));
    for (var i = 0; i < 4; i++) {
      final sx = src[i][0], sy = src[i][1];
      final dx = dst[i][0], dy = dst[i][1];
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
        final f = a[row][col];
        for (var k = col; k < 9; k++) {
          a[row][k] -= f * a[col][k];
        }
      }
    }
    return [
      a[0][8], a[1][8], a[2][8],
      a[3][8], a[4][8], a[5][8],
      a[6][8], a[7][8], 1.0,
    ];
  }
}
