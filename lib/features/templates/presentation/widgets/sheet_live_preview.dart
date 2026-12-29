import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/models/classroom_models.dart';
import '../../../../core/models/template_spec.dart';
import '../../domain/layout_calculator.dart';
import '../../pdf/aruco_renderer.dart';

/// Widget assinatura do Gabarito IA ("FolhaViva"):
/// desenha a folha A4 vetorial real em milímetros proporcionais com os
/// 4 marcadores ArUco `DICT_4X4_50`, QR Code, linhas de corte (`2/A4`, `4/A4`),
/// cabeçalho modular, grade de matrícula, bolhas `P/M/G` e overlay opcional
/// de leitura OMR (verde acerto, vermelho erro, âmbar conflito).
class SheetLivePreview extends StatelessWidget {
  const SheetLivePreview({
    super.key,
    required this.spec,
    this.examTitle = 'Avaliação bimestral',
    this.schoolName = 'E.E. Monteiro Lobato',
    this.className = '9º Ano B',
    this.subject,
    this.studentName,
    this.showOnlySingleCard = false,
    this.cleanPrintMode = false,
    this.qrPayloadRaw,
    this.overlayAnswers,
    this.overlayKey,
    this.onTap,
  });

  final TemplateSpec spec;
  final String examTitle;
  final String schoolName;
  final String className;
  final String? subject;
  final String? studentName;
  final bool showOnlySingleCard;
  final bool cleanPrintMode;
  final String? qrPayloadRaw;
  final Map<int, QuestionReadResult>? overlayAnswers;
  final Map<int, AnswerKeyItem>? overlayKey;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final layout = LayoutCalculator.calculate(spec);
    final aspect = showOnlySingleCard
        ? layout.cardWidthMm / layout.cardHeightMm
        : layout.pageWidthMm / layout.pageHeightMm;

    final sheet = AspectRatio(
      aspectRatio: aspect,
      child: Container(
        decoration: BoxDecoration(
          color: cleanPrintMode ? Colors.white : AppColors.folha,
          borderRadius: BorderRadius.circular(cleanPrintMode ? 0 : 2),
          border: cleanPrintMode
              ? null
              : Border.all(
                  color: layout.hasOverflow
                      ? AppColors.vermelhoErro.withValues(alpha: 0.65)
                      : AppColors.bordaForte,
                  width: 1,
                ),
          // Única sombra sutil no app inteiro: representa a folha física sobre a prancheta.
          boxShadow: cleanPrintMode
              ? null
              : [
                  BoxShadow(
                    color: AppColors.tinta.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(cleanPrintMode ? 0 : 2),
          child: CustomPaint(
            painter: _SheetPainter(
              spec: spec,
              layout: layout,
              examTitle: examTitle,
              schoolName: schoolName,
              className: className,
              subject: subject,
              studentName: studentName,
              showOnlySingleCard: showOnlySingleCard,
              cleanPrintMode: cleanPrintMode,
              qrPayloadRaw: qrPayloadRaw,
              overlayAnswers: overlayAnswers,
              overlayKey: overlayKey,
            ),
          ),
        ),
      ),
    );

    if (onTap == null) return sheet;
    return GestureDetector(onTap: onTap, child: sheet);
  }
}

class _SheetPainter extends CustomPainter {
  _SheetPainter({
    required this.spec,
    required this.layout,
    required this.examTitle,
    required this.schoolName,
    required this.className,
    required this.subject,
    required this.studentName,
    required this.showOnlySingleCard,
    required this.cleanPrintMode,
    required this.qrPayloadRaw,
    required this.overlayAnswers,
    required this.overlayKey,
  });

  final TemplateSpec spec;
  final LayoutCalculationResult layout;
  final String examTitle;
  final String schoolName;
  final String className;
  final String? subject;
  final String? studentName;
  final bool showOnlySingleCard;
  final bool cleanPrintMode;
  final String? qrPayloadRaw;
  final Map<int, QuestionReadResult>? overlayAnswers;
  final Map<int, AnswerKeyItem>? overlayKey;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = showOnlySingleCard
        ? size.width / layout.cardWidthMm
        : size.width / layout.pageWidthMm;

    if (showOnlySingleCard) {
      _drawCard(
        canvas,
        Rect.fromLTWH(0, 0, layout.cardWidthMm * scale, layout.cardHeightMm * scale),
        scale,
        detailed: true,
      );
      return;
    }

    // Linhas de corte tracejadas entre cartões N-up.
    if (spec.page.cutLine && spec.page.cardsPerPage > 1) {
      final cutPaint = Paint()
        ..color = AppColors.grafiteSuave.withValues(alpha: 0.7)
        ..strokeWidth = 0.9;
      if (spec.page.cardsPerPage == 2) {
        if (spec.page.orientation == PageOrientation.landscape) {
          _drawDashedLine(
            canvas,
            Offset(size.width / 2, 0),
            Offset(size.width / 2, size.height),
            cutPaint,
          );
        } else {
          _drawDashedLine(
            canvas,
            Offset(0, size.height / 2),
            Offset(size.width, size.height / 2),
            cutPaint,
          );
        }
      } else if (spec.page.cardsPerPage == 4) {
        _drawDashedLine(
          canvas,
          Offset(size.width / 2, 0),
          Offset(size.width / 2, size.height),
          cutPaint,
        );
        _drawDashedLine(
          canvas,
          Offset(0, size.height / 2),
          Offset(size.width, size.height / 2),
          cutPaint,
        );
      }
    }

    for (var i = 0; i < layout.cardSlots.length; i++) {
      final slot = layout.cardSlots[i];
      _drawCard(
        canvas,
        Rect.fromLTWH(
          slot.x * scale,
          slot.y * scale,
          slot.w * scale,
          slot.h * scale,
        ),
        scale,
        detailed: i == 0 || spec.page.cardsPerPage <= 4,
      );
    }
  }

  void _drawCard(Canvas canvas, Rect rect, double scale, {required bool detailed}) {
    canvas.save();
    canvas.translate(rect.left, rect.top);
    canvas.clipRect(Offset.zero & rect.size);

    // Moldura sutil do cartão recortável (omitida no print limpo do modo compacto).
    if (!(cleanPrintMode && spec.page.isCompact)) {
      canvas.drawRect(
        Offset.zero & rect.size,
        Paint()
          ..color = AppColors.borda.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6,
      );
    }

    // 4 marcadores ArUco (IDs 0..3).
    final fSize = layout.effectiveFiducialSizeMm;
    final halfF = fSize / 2.0;
    _drawAruco(canvas, spec.fiducials.topLeftId,
        (layout.tlCenterX - halfF) * scale, (layout.tlCenterY - halfF) * scale, fSize * scale);
    _drawAruco(canvas, spec.fiducials.topRightId,
        (layout.trCenterX - halfF) * scale, (layout.trCenterY - halfF) * scale, fSize * scale);
    _drawAruco(canvas, spec.fiducials.bottomRightId,
        (layout.brCenterX - halfF) * scale, (layout.brCenterY - halfF) * scale, fSize * scale);
    _drawAruco(canvas, spec.fiducials.bottomLeftId,
        (layout.blCenterX - halfF) * scale, (layout.blCenterY - halfF) * scale, fSize * scale);

    // QR Code real fiel à posição (opcional).
    if (spec.qr.enabled) {
      final qrRect = Rect.fromLTWH(
        layout.qrRectMm.x * scale,
        layout.qrRectMm.y * scale,
        layout.qrRectMm.w * scale,
        layout.qrRectMm.h * scale,
      );
      _drawQrGlyph(canvas, qrRect);
    }

    if (spec.header.isSchoolTable && layout.tableRectMm != null) {
      _drawSchoolTable(canvas, scale);
      canvas.restore();
      return;
    }

    // Cabeçalho.
    final hdrRect = Rect.fromLTWH(
      layout.headerRectMm.x * scale,
      layout.headerRectMm.y * scale,
      layout.headerRectMm.w * scale,
      layout.headerRectMm.h * scale,
    );
    canvas.drawRect(
      hdrRect,
      Paint()
        ..color = AppColors.bordaForte
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6,
    );
    if (hdrRect.height > 10 && detailed) {
      if (spec.header.showSchoolName) {
        _drawText(
          canvas,
          schoolName,
          Offset(hdrRect.left + 3, hdrRect.top + 2),
          (hdrRect.height * 0.17).clamp(4.0, 9.0),
          AppColors.grafite,
          maxWidth: hdrRect.width - 6,
        );
      }
      if (spec.header.showTitle) {
        _drawText(
          canvas,
          examTitle,
          Offset(hdrRect.left + 3, hdrRect.top + hdrRect.height * 0.28),
          (hdrRect.height * 0.22).clamp(4.5, 11.5),
          AppColors.tinta,
          bold: true,
          maxWidth: hdrRect.width - 6,
        );
      }
      final subLine = studentName ??
          (spec.studentId.mode == StudentIdMode.qrPreprinted
              ? '01 Alice Ferreira ($className)'
              : 'Nome: ___________________');
      if (hdrRect.height > 18) {
        _drawText(
          canvas,
          subLine,
          Offset(hdrRect.left + 3, hdrRect.bottom - hdrRect.height * 0.31),
          (hdrRect.height * 0.16).clamp(3.8, 8.5),
          spec.studentId.mode == StudentIdMode.qrPreprinted
              ? AppColors.azulBic
              : AppColors.grafite,
          bold: spec.studentId.mode == StudentIdMode.qrPreprinted,
          maxWidth: hdrRect.width - 6,
        );
      }
    }

    // Grade lateral de matrícula (roll_bubbles).
    if (layout.rollRectMm != null) {
      final rr = Rect.fromLTWH(
        layout.rollRectMm!.x * scale,
        layout.rollRectMm!.y * scale,
        layout.rollRectMm!.w * scale,
        layout.rollRectMm!.h * scale,
      );
      canvas.drawRect(
        rr,
        Paint()
          ..color = AppColors.bordaForte
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6,
      );
      for (final col in layout.rollColumns) {
        for (final b in col.bubbles) {
          _drawBubble(
            canvas,
            Offset(b.cxMm * scale, b.cyMm * scale),
            b.radiusMm * scale,
            label: b.value,
            fillColor: null,
            strokeColor: AppColors.grafite,
          );
        }
      }
    }

    // Cabeçalhos das seções.
    for (final sh in layout.sectionHeaders) {
      if (sh.title.isNotEmpty) {
        _drawText(
          canvas,
          sh.title,
          Offset(sh.xMm * scale, sh.yMm * scale),
          (3.2 * scale).clamp(3.6, 8.5),
          AppColors.tinta,
          bold: true,
          maxWidth: sh.widthMm * scale,
        );
      }
      if (sh.showOptionHeaders) {
        for (var i = 0; i < sh.options.length; i++) {
          _drawText(
            canvas,
            sh.options[i],
            Offset(sh.optionCentersXMm[i] * scale - 2.2, (sh.yMm + 4.4) * scale),
            (2.8 * scale).clamp(3.2, 7.2),
            AppColors.grafite,
            bold: true,
          );
        }
      }
    }

    // Questões objetivas e bolhas (com overlay OMR opcional).
    for (final row in layout.questionRows) {
      final qNum = row.questionNumber;
      final fontSize = (2.8 * scale).clamp(3.2, 8.0);
      _drawText(
        canvas,
        qNum.toString().padLeft(2, '0'),
        Offset(row.labelXMm * scale, (row.labelYMm - 1.3) * scale),
        fontSize,
        AppColors.tinta,
        bold: true,
      );

      final read = overlayAnswers?[qNum];
      final key = overlayKey?[qNum];

      for (final b in row.bubbles) {
        Color? fill;
        Color stroke = AppColors.tinta.withValues(alpha: 0.78);
        Color? innerRing;

        if (read != null && key != null) {
          final isSelected = read.selected.contains(b.value);
          final isCorrectOpt = key.correctOptions.contains(b.value);

          if (key.isAnnulled) {
            if (isSelected) fill = AppColors.ambarAtencao.withValues(alpha: 0.65);
          } else if (read.state == BubbleReadState.multiple && isSelected) {
            fill = AppColors.ambarAtencao;
            stroke = AppColors.ambarAtencao;
          } else if (read.state == BubbleReadState.ambiguous && isSelected) {
            fill = AppColors.ambarAtencao.withValues(alpha: 0.55);
            stroke = AppColors.ambarAtencao;
          } else if (isSelected && isCorrectOpt) {
            fill = AppColors.verdeAcerto;
            stroke = AppColors.verdeAcerto;
          } else if (isSelected && !isCorrectOpt) {
            fill = AppColors.vermelhoErro;
            stroke = AppColors.vermelhoErro;
          } else if (!isSelected && isCorrectOpt) {
            innerRing = AppColors.ambarAtencao;
            stroke = AppColors.ambarAtencao;
          }
        }

        _drawBubble(
          canvas,
          Offset(b.cxMm * scale, b.cyMm * scale),
          b.radiusMm * scale,
          label: spec.bubbleStyle.labelPlacement == BubbleLabelPlacement.inside
              ? b.value
              : null,
          fillColor: fill,
          strokeColor: stroke,
          correctHintColor: innerRing,
        );
      }
    }

    // Blocos de nota discursiva.
    for (final disc in layout.discursiveBlocks) {
      final blockRect = Rect.fromLTWH(
        disc.xMm * scale,
        disc.yMm * scale,
        disc.widthMm * scale,
        ((spec.bubbleStyle.diameterMm + spec.bubbleStyle.minVerticalGapMm) * 2 +
                8.5) *
            scale,
      );
      canvas.drawRect(
        blockRect,
        Paint()
          ..color = AppColors.bordaForte
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6,
      );
      _drawText(
        canvas,
        disc.label,
        Offset(blockRect.left + 2.5, blockRect.top + 1.5),
        (2.8 * scale).clamp(3.2, 7.5),
        AppColors.tinta,
        bold: true,
        maxWidth: blockRect.width - 5,
      );
      for (final b in [...disc.integerBubbles, ...disc.decimalBubbles]) {
        _drawBubble(
          canvas,
          Offset(b.cxMm * scale, b.cyMm * scale),
          b.radiusMm * scale,
          label: b.value,
          fillColor: null,
          strokeColor: AppColors.grafite,
        );
      }
    }

    canvas.restore();
  }

  void _drawSchoolTable(Canvas canvas, double scale) {
    final tbl = layout.tableRectMm!;
    final tblRect = Rect.fromLTWH(
      tbl.x * scale,
      tbl.y * scale,
      tbl.w * scale,
      tbl.h * scale,
    );
    final tblRRect = RRect.fromRectAndRadius(
      tblRect,
      Radius.circular(1.6 * scale),
    );

    const bannerBg = Color(0xFFE7EEF6);
    const zebraBg = Color(0xFFF4F7FB);
    const borderColor = Color(0xFF9AA7B8);
    const dividerColor = Color(0xFFC0CAD6);
    const pillBlue = Color(0xFF2255C8);
    const inkColor = Color(0xFF1E293B);

    final bannerH = layout.tableBannerHeightMm * scale;
    final subH = layout.tableSubHeaderHeightMm * scale;
    final labelW = layout.tableLabelColWidthMm * scale;
    final rowPitch = layout.tableRowPitchMm * scale;
    final rowsStartY = (layout.contentTopMm + layout.tableSubHeaderHeightMm) * scale;

    canvas.save();
    canvas.clipRRect(tblRRect);

    // Fundo branco base.
    canvas.drawRect(tblRect, Paint()..color = Colors.white);

    // Banner superior da disciplina (largura total sem QR, ou ao lado do QR).
    final bannerRect = !spec.qr.enabled
        ? Rect.fromLTWH(tblRect.left, tblRect.top, tblRect.width, bannerH)
        : Rect.fromLTWH(
            layout.headerRectMm.x * scale,
            layout.headerRectMm.y * scale,
            layout.headerRectMm.w * scale,
            bannerH,
          );
    canvas.drawRect(bannerRect, Paint()..color = bannerBg);

    // Faixas alternadas (zebra).
    for (var r = 0; r < layout.tableRowsPerColumn; r++) {
      if (r.isOdd) {
        canvas.drawRect(
          Rect.fromLTWH(tblRect.left, rowsStartY + r * rowPitch, tblRect.width, rowPitch),
          Paint()..color = zebraBg,
        );
      }
    }

    // Linhas horizontais.
    final divPaint = Paint()
      ..color = dividerColor
      ..strokeWidth = 0.65;
    final bannerBottomY = tblRect.top + bannerH;
    canvas.drawLine(
      Offset(tblRect.left, bannerBottomY),
      Offset(tblRect.right, bannerBottomY),
      divPaint,
    );
    canvas.drawLine(
      Offset(tblRect.left, rowsStartY),
      Offset(tblRect.right, rowsStartY),
      divPaint,
    );
    for (var r = 1; r < layout.tableRowsPerColumn; r++) {
      final ly = rowsStartY + r * rowPitch;
      canvas.drawLine(
        Offset(tblRect.left, ly),
        Offset(tblRect.right, ly),
        divPaint,
      );
    }

    // Linhas verticais das colunas e divisória após QUESTÃO.
    final colDivPaint = Paint()
      ..color = const Color(0xFFAEBACC)
      ..strokeWidth = 0.85;
    for (var i = 0; i < layout.sectionHeaders.length; i++) {
      final sh = layout.sectionHeaders[i];
      if (i > 0) {
        final vx = sh.xMm * scale;
        canvas.drawLine(
          Offset(vx, bannerBottomY),
          Offset(vx, tblRect.bottom),
          colDivPaint,
        );
      }
      final lx = sh.xMm * scale + labelW;
      canvas.drawLine(
        Offset(lx, bannerBottomY),
        Offset(lx, tblRect.bottom),
        divPaint,
      );
    }

    // Título da disciplina (centralizado em itálico).
    final bannerTitle = (subject != null && subject!.trim().isNotEmpty)
        ? subject!.trim()
        : ((spec.header.subjectLabel?.trim().isNotEmpty ?? false)
            ? spec.header.subjectLabel!.trim()
            : (examTitle.trim().isNotEmpty
                ? examTitle.trim()
                : 'NOME DA DISCIPLINA'));
    final titleTp = TextPainter(
      text: TextSpan(
        text: bannerTitle,
        style: TextStyle(
          fontSize: (3.2 * scale).clamp(5.0, 12.0),
          fontWeight: FontWeight.w600,
          fontStyle: FontStyle.italic,
          color: inkColor,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: bannerRect.width - 8);
    titleTp.paint(
      canvas,
      Offset(
        bannerRect.center.dx - titleTp.width / 2,
        bannerRect.center.dy - titleTp.height / 2,
      ),
    );

    // Cabeçalho QUESTÃO | A B C D E por coluna.
    for (final sh in layout.sectionHeaders) {
      final qHeaderCenter = Offset(sh.xMm * scale + labelW / 2, bannerBottomY + subH / 2);
      final qTp = TextPainter(
        text: TextSpan(
          text: 'QUESTÃO',
          style: TextStyle(
            fontSize: (1.95 * scale).clamp(3.6, 8.2),
            fontWeight: FontWeight.w700,
            color: inkColor,
          ),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout();
      qTp.paint(canvas, qHeaderCenter - Offset(qTp.width / 2, qTp.height / 2));

      for (var i = 0; i < sh.options.length; i++) {
        final optCenter = Offset(sh.optionCentersXMm[i] * scale, bannerBottomY + subH / 2);
        final oTp = TextPainter(
          text: TextSpan(
            text: sh.options[i],
            style: TextStyle(
              fontSize: (2.15 * scale).clamp(3.8, 8.8),
              fontWeight: FontWeight.w700,
              color: inkColor,
            ),
          ),
          maxLines: 1,
          textDirection: TextDirection.ltr,
        )..layout();
        oTp.paint(canvas, optCenter - Offset(oTp.width / 2, oTp.height / 2));
      }
    }

    // Selos azuis dos números + bolhas com letra interna (com overlay OMR opcional).
    final pillW = 7.4 * scale;
    final pillH = math.min(4.2, layout.tableRowPitchMm - 1.2) * scale;
    final pillRadius = Radius.circular(1.0 * scale);
    final pillPaint = Paint()..color = pillBlue;

    for (final row in layout.questionRows) {
      final qNum = row.questionNumber;
      final pcx = row.labelXMm * scale + labelW / 2;
      final pcy = row.labelYMm * scale;
      final pillRect = Rect.fromCenter(
        center: Offset(pcx, pcy),
        width: pillW,
        height: pillH,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(pillRect, pillRadius), pillPaint);
      final nTp = TextPainter(
        text: TextSpan(
          text: qNum.toString().padLeft(2, '0'),
          style: TextStyle(
            fontSize: (2.15 * scale).clamp(3.8, 8.5),
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout();
      nTp.paint(canvas, Offset(pcx - nTp.width / 2, pcy - nTp.height / 2));

      final read = overlayAnswers?[qNum];
      final key = overlayKey?[qNum];
      for (final b in row.bubbles) {
        Color? fill;
        Color stroke = const Color(0xFF5B6573);
        Color? innerRing;

        if (read != null && key != null) {
          final isSelected = read.selected.contains(b.value);
          final isCorrectOpt = key.correctOptions.contains(b.value);

          if (key.isAnnulled) {
            if (isSelected) fill = AppColors.ambarAtencao.withValues(alpha: 0.65);
          } else if (read.state == BubbleReadState.multiple && isSelected) {
            fill = AppColors.ambarAtencao;
            stroke = AppColors.ambarAtencao;
          } else if (read.state == BubbleReadState.ambiguous && isSelected) {
            fill = AppColors.ambarAtencao.withValues(alpha: 0.55);
            stroke = AppColors.ambarAtencao;
          } else if (isSelected && isCorrectOpt) {
            fill = AppColors.verdeAcerto;
            stroke = AppColors.verdeAcerto;
          } else if (isSelected && !isCorrectOpt) {
            fill = AppColors.vermelhoErro;
            stroke = AppColors.vermelhoErro;
          } else if (!isSelected && isCorrectOpt) {
            innerRing = AppColors.ambarAtencao;
            stroke = AppColors.ambarAtencao;
          }
        }

        _drawBubble(
          canvas,
          Offset(b.cxMm * scale, b.cyMm * scale),
          b.radiusMm * scale,
          label: b.value,
          fillColor: fill,
          strokeColor: stroke,
          correctHintColor: innerRing,
        );
      }
    }

    canvas.restore();

    // Moldura externa arredondada.
    canvas.drawRRect(
      tblRRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85,
    );
  }

  void _drawBubble(
    Canvas canvas,
    Offset center,
    double radius, {
    String? label,
    Color? fillColor,
    required Color strokeColor,
    Color? correctHintColor,
  }) {
    final isOval = spec.bubbleStyle.shape == BubbleShape.oval;
    final rect = Rect.fromCenter(
      center: center,
      width: isOval ? radius * 2.4 : radius * 2,
      height: radius * 2,
    );

    if (fillColor != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        Paint()..color = fillColor,
      );
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = correctHintColor != null ? 1.4 : 0.7,
    );

    if (correctHintColor != null) {
      canvas.drawCircle(
        center,
        radius * 0.42,
        Paint()..color = correctHintColor,
      );
    }

    if (label != null && radius >= 3.2) {
      _drawCenteredText(
        canvas,
        label,
        center,
        (radius * 0.92).clamp(3.4, 7.2),
        fillColor != null ? Colors.white : AppColors.grafiteSuave,
      );
    }
  }

  void _drawAruco(Canvas canvas, int id, double left, double top, double size) {
    final matrix = ArucoRenderer.matrixFor(id);
    final cell = size / 6.0;
    final white = Paint()..color = Colors.white;
    final black = Paint()..color = AppColors.tinta;
    canvas.drawRect(Rect.fromLTWH(left, top, size, size), white);
    for (var r = 0; r < 6; r++) {
      for (var c = 0; c < 6; c++) {
        if (matrix[r][c] == 1) {
          canvas.drawRect(
            Rect.fromLTWH(left + c * cell, top + r * cell, cell + 0.25, cell + 0.25),
            black,
          );
        }
      }
    }
  }

  void _drawQrGlyph(Canvas canvas, Rect rect) {
    final white = Paint()..color = Colors.white;
    final dark = Paint()..color = AppColors.tinta;
    canvas.drawRect(rect, white);

    final data = qrPayloadRaw ?? 'v1|a1b2c3d4|000000|A|';
    final qr = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qr);
    final count = qrImage.moduleCount;
    const quietModules = 1;
    final boxSide = rect.width < rect.height ? rect.width : rect.height;
    final mod = boxSide / (count + quietModules * 2);
    final startX = rect.left + (rect.width - mod * count) / 2.0;
    final startY = rect.top + (rect.height - mod * count) / 2.0;

    for (var r = 0; r < count; r++) {
      for (var c = 0; c < count; c++) {
        if (qrImage.isDark(r, c)) {
          canvas.drawRect(
            Rect.fromLTWH(
              startX + c * mod,
              startY + r * mod,
              mod + 0.05,
              mod + 0.05,
            ),
            dark,
          );
        }
      }
    }
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    final total = (p2 - p1).distance;
    const dash = 5.0;
    const gap = 4.0;
    final dir = (p2 - p1) / total;
    var dist = 0.0;
    while (dist < total) {
      final end = (dist + dash).clamp(0.0, total);
      canvas.drawLine(p1 + dir * dist, p1 + dir * end, paint);
      dist += dash + gap;
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset,
    double fontSize,
    Color color, {
    bool bold = false,
    double? maxWidth,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          color: color,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth ?? double.infinity);
    tp.paint(canvas, offset);
  }

  void _drawCenteredText(
    Canvas canvas,
    String text,
    Offset center,
    double fontSize,
    Color color,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _SheetPainter oldDelegate) =>
      oldDelegate.spec != spec ||
      oldDelegate.schoolName != schoolName ||
      oldDelegate.examTitle != examTitle ||
      oldDelegate.subject != subject ||
      oldDelegate.studentName != studentName ||
      oldDelegate.cleanPrintMode != cleanPrintMode ||
      oldDelegate.qrPayloadRaw != qrPayloadRaw ||
      oldDelegate.overlayAnswers != overlayAnswers ||
      oldDelegate.overlayKey != overlayKey;
}
