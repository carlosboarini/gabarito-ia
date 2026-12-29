import 'dart:math' as math;

import '../../../core/models/template_spec.dart';

class MmRect {
  const MmRect({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  final double x;
  final double y;
  final double w;
  final double h;

  double get right => x + w;
  double get bottom => y + h;
}

class PlacedBubble {
  const PlacedBubble({
    required this.value,
    required this.cxMm,
    required this.cyMm,
    required this.radiusMm,
  });

  final String value;
  final double cxMm;
  final double cyMm;
  final double radiusMm;
}

class PlacedQuestionRow {
  const PlacedQuestionRow({
    required this.sectionId,
    required this.questionNumber,
    required this.labelXMm,
    required this.labelYMm,
    required this.bubbles,
    this.rowIndexInColumn = 0,
  });

  final String sectionId;
  final int questionNumber;
  final double labelXMm;
  final double labelYMm;
  final List<PlacedBubble> bubbles;
  final int rowIndexInColumn;
}

class PlacedSectionHeader {
  const PlacedSectionHeader({
    required this.sectionId,
    required this.title,
    required this.xMm,
    required this.yMm,
    required this.widthMm,
    required this.showOptionHeaders,
    required this.options,
    required this.optionCentersXMm,
  });

  final String sectionId;
  final String title;
  final double xMm;
  final double yMm;
  final double widthMm;
  final bool showOptionHeaders;
  final List<String> options;
  final List<double> optionCentersXMm;
}

class PlacedRollColumn {
  const PlacedRollColumn({required this.digitIndex, required this.bubbles});
  final int digitIndex;
  final List<PlacedBubble> bubbles;
}

class PlacedDiscursiveBlock {
  const PlacedDiscursiveBlock({
    required this.sectionId,
    required this.label,
    required this.xMm,
    required this.yMm,
    required this.widthMm,
    required this.integerBubbles,
    required this.decimalBubbles,
  });

  final String sectionId;
  final String label;
  final double xMm;
  final double yMm;
  final double widthMm;
  final List<PlacedBubble> integerBubbles;
  final List<PlacedBubble> decimalBubbles;
}

class AutoFitSuggestion {
  const AutoFitSuggestion({
    required this.id,
    required this.label,
    required this.description,
    required this.apply,
  });

  final String id;
  final String label;
  final String description;
  final TemplateSpec Function(TemplateSpec current) apply;
}

/// Resultado geométrico completo de UM cartão (em mm dentro do próprio cartão)
/// mais o `ComputedLayout` normalizado `[0..1]` relativo aos centros ArUco.
class LayoutCalculationResult {
  const LayoutCalculationResult({
    required this.pageWidthMm,
    required this.pageHeightMm,
    required this.cardWidthMm,
    required this.cardHeightMm,
    required this.cardSlots,
    required this.fiducialBox,
    required this.qrRectMm,
    required this.headerRectMm,
    required this.contentTopMm,
    required this.sectionHeaders,
    required this.questionRows,
    required this.rollRectMm,
    required this.rollColumns,
    required this.discursiveBlocks,
    required this.hasOverflow,
    required this.overflowMm,
    required this.suggestions,
    required this.computedLayout,
    required this.warnings,
    required this.effectiveFiducialSizeMm,
    this.tableRectMm,
    this.tableBannerHeightMm = 0.0,
    this.tableSubHeaderHeightMm = 0.0,
    this.tableLabelColWidthMm = 0.0,
    this.tableRowPitchMm = 0.0,
    this.tableRowsPerColumn = 0,
  });

  final double pageWidthMm;
  final double pageHeightMm;
  final double cardWidthMm;
  final double cardHeightMm;
  final List<MmRect> cardSlots;

  /// Retângulo formado pelos CENTROS dos 4 marcadores ArUco (coordenadas do cartão).
  final MmRect fiducialBox;
  final MmRect qrRectMm;
  final MmRect headerRectMm;
  final double contentTopMm;
  final List<PlacedSectionHeader> sectionHeaders;
  final List<PlacedQuestionRow> questionRows;
  final MmRect? rollRectMm;
  final List<PlacedRollColumn> rollColumns;
  final List<PlacedDiscursiveBlock> discursiveBlocks;
  final bool hasOverflow;
  final double overflowMm;
  final List<AutoFitSuggestion> suggestions;
  final ComputedLayout computedLayout;
  final List<String> warnings;

  /// Tamanho efetivo (em mm) dos marcadores ArUco após clamp do modo compacto.
  final double effectiveFiducialSizeMm;

  /// Metadados geométricos quando `spec.header.isSchoolTable == true`.
  final MmRect? tableRectMm;
  final double tableBannerHeightMm;
  final double tableSubHeaderHeightMm;
  final double tableLabelColWidthMm;
  final double tableRowPitchMm;
  final int tableRowsPerColumn;

  /// Centros dos 4 ArUco no sistema do cartão.
  double get tlCenterX => fiducialBox.x;
  double get tlCenterY => fiducialBox.y;
  double get trCenterX => fiducialBox.right;
  double get trCenterY => fiducialBox.y;
  double get brCenterX => fiducialBox.right;
  double get brCenterY => fiducialBox.bottom;
  double get blCenterX => fiducialBox.x;
  double get blCenterY => fiducialBox.bottom;
}

/// Motor geométrico único (`TemplateSpec v1 -> LayoutCalculationResult`).
/// Alimenta `FolhaViva` (preview), `PdfSheetGenerator` (PDF vetorial) e `OmrEngine`.
class LayoutCalculator {
  const LayoutCalculator._();

  static const double canonicalPxPerMm = 10.0;

  static LayoutCalculationResult calculate(TemplateSpec spec) {
    final isCompact = spec.page.isCompact;
    final isSchoolTable = spec.header.isSchoolTable;
    final hasQr = spec.qr.enabled;
    final tight = isCompact || spec.page.tightFiducials;
    final compact = isCompact || spec.header.compact || spec.page.cardsPerPage >= 2;

    // 1. Métricas de fiduciais ArUco, QR, cabeçalho e bolhas.
    final fSize = isCompact
        ? math.min(spec.fiducials.sizeMm, isSchoolTable ? 6.0 : 7.0)
        : spec.fiducials.sizeMm;
    final fQuiet = isCompact
        ? math.max(isSchoolTable ? 1.6 : 1.8, math.min(spec.fiducials.quietZoneMm, 2.2))
        : spec.fiducials.quietZoneMm;
    final fInset = fQuiet + fSize / 2.0;

    final innerPadX = fSize / 2.0 +
        (tight ? (isSchoolTable ? 1.6 : 1.8) : math.max(2.0, fQuiet * 0.8));
    final innerPadY = fSize / 2.0 +
        (tight ? (isSchoolTable ? 1.6 : 1.8) : math.max(2.0, fQuiet * 0.8));

    final qrSize = hasQr
        ? (isCompact
            ? math.max(14.0, math.min(spec.qr.sizeMm, 15.5))
            : math.min(spec.qr.sizeMm, spec.page.cardsPerPage == 4 ? 15.0 : 22.0))
        : 0.0;
    final qrQuiet = hasQr
        ? (isCompact ? math.min(spec.qr.quietZoneMm, 1.5) : spec.qr.quietZoneMm)
        : 0.0;

    final hasHeaderText = spec.header.showSchoolName || spec.header.showTitle;
    final minHeaderH = isCompact
        ? (hasHeaderText ? 12.0 : qrSize)
        : (spec.page.cardsPerPage == 4
            ? 13.0
            : (spec.page.cardsPerPage == 2 ? 17.5 : 22.0));
    final extraFieldH = compact
        ? 0.0
        : (spec.header.fields.length >= 4
            ? 6.0
            : (spec.header.fields.length >= 2 ? 3.5 : 0.0));
    final instrH = spec.header.showInstructions ? (compact ? 3.2 : 5.5) : 0.0;
    final tableBannerH = isSchoolTable
        ? (hasQr ? math.max(6.8, qrSize + 0.6) : 6.8)
        : 0.0;
    final headerH = isSchoolTable
        ? tableBannerH
        : (hasQr
            ? math.max(
                qrSize + (isCompact ? 0.6 : qrQuiet * 0.5),
                minHeaderH + extraFieldH + instrH,
              )
            : minHeaderH + extraFieldH + instrH);
    final bodyGap = isSchoolTable ? 0.0 : (isCompact ? 1.5 : (compact ? 2.2 : 3.8));

    final bubbleD = spec.bubbleStyle.diameterMm;
    final bubbleR = bubbleD / 2.0;
    final hGap = spec.bubbleStyle.minHorizontalGapMm;
    final vGap = spec.bubbleStyle.minVerticalGapMm;
    final effHGap = isSchoolTable ? math.max(hGap, 1.8) : hGap;
    final effVGap = isSchoolTable ? math.max(vGap, 2.0) : vGap;
    final isOval = spec.bubbleStyle.shape == BubbleShape.oval;
    final bubbleDrawW = isOval ? bubbleD * 1.2 : bubbleD;

    final warnings = <String>[];

    // 2. Dimensões exatas do bloco de matrícula (roll_bubbles).
    var rollW = 0.0;
    var rollH = 0.0;
    var rollHeaderH = 0.0;
    var rollColPitch = 0.0;
    var rollRowPitch = 0.0;
    final rollGap = compact ? 2.2 : 3.5;
    final hasRoll = spec.studentId.mode == StudentIdMode.rollBubbles;
    final rollDigits = (spec.studentId.rollDigits ?? 2).clamp(1, 6);

    if (hasRoll) {
      rollColPitch = bubbleDrawW + math.max(0.8, effHGap * 0.75);
      rollRowPitch = bubbleD + math.max(0.8, effVGap * 0.75);
      rollW = rollDigits * rollColPitch + 6.5;
      rollHeaderH = compact ? 5.5 : 7.5;
      rollH = rollHeaderH + 10 * rollRowPitch + 2.0;

      if (spec.page.cardsPerPage == 4 && !isCompact) {
        warnings.add('Modo pré-identificado (QR) economiza espaço em 4 por A4.');
      }
    }

    // 3. Dimensões exatas das seções objetivas e discursivas.
    final objectiveSections =
        spec.sections.where((s) => s.isObjective).toList();
    final discursiveSections =
        spec.sections.where((s) => s.type == SectionType.discursiveScore).toList();

    final colGapMm = isSchoolTable
        ? 0.0
        : (isCompact ? 2.2 : (spec.page.cardsPerPage == 4 ? 2.5 : 3.2));
    final labelAreaW = isSchoolTable
        ? 12.0
        : (isCompact ? 4.8 : (spec.page.cardsPerPage == 4 ? 5.2 : 5.6));
    final rowPitch = bubbleD + effVGap;
    final optPitch = bubbleDrawW + effHGap;
    final sectionTitleH = isSchoolTable ? 0.0 : (compact ? 4.8 : 5.8);
    final optionHeaderH = isSchoolTable
        ? 5.4
        : (spec.bubbleStyle.labelPlacement == BubbleLabelPlacement.columnHeader
            ? (compact ? 3.5 : 4.2)
            : 0.0);

    final totalObjCols = objectiveSections.fold<int>(
      0,
      (sum, s) => sum + s.columns.clamp(1, 4),
    );
    final safeTotalCols = math.max(1, totalObjCols);

    var exactObjW = 0.0;
    var maxObjH = 0.0;
    var maxRowsPerCol = 0;
    final secNeededColWidths = <String, double>{};
    for (final section in objectiveSections) {
      final secCols = section.columns.clamp(1, 4);
      final qCount = section.questionCount ?? 0;
      final options = section.options ?? const ['A', 'B', 'C', 'D', 'E'];
      final perCol = (qCount / secCols).ceil();
      maxRowsPerCol = math.max(maxRowsPerCol, perCol);
      final neededColW = isSchoolTable
          ? labelAreaW + 2.0 + options.length * optPitch - effHGap + 2.0
          : labelAreaW + options.length * optPitch - effHGap + 1.0;
      final neededColH = sectionTitleH + optionHeaderH + perCol * rowPitch;
      secNeededColWidths[section.id] = neededColW;
      exactObjW += secCols * neededColW;
      maxObjH = math.max(maxObjH, neededColH);
    }
    if (objectiveSections.isNotEmpty) {
      exactObjW += (safeTotalCols - 1) * colGapMm;
    }

    var discursiveTotalH = 0.0;
    var maxDiscW = 0.0;
    for (final sec in discursiveSections) {
      final cfg = sec.discursiveConfig;
      if (cfg == null) continue;
      final intCount = cfg.integerMax - cfg.integerMin + 1;
      final decCount = cfg.decimalValues.length;
      final neededDiscW = 14.0 + math.max(intCount, decCount) * optPitch;
      maxDiscW = math.max(maxDiscW, neededDiscW);
      discursiveTotalH += (bubbleD + effVGap) * 2 + 10.5;
    }
    if (discursiveSections.isNotEmpty) {
      discursiveTotalH += 2.0;
    }

    final minHeaderInnerW = hasQr
        ? (qrSize + qrQuiet + (hasHeaderText ? 20.0 : 4.0))
        : (isSchoolTable ? 36.0 : (hasHeaderText ? 24.0 : 12.0));
    final contentGridW = math.max(exactObjW, maxDiscW);
    final tightInnerW = math.max(
      minHeaderInnerW,
      (hasRoll ? rollW + rollGap : 0.0) + contentGridW,
    );
    final mainBodyH = math.max(rollH, maxObjH);
    final tightInnerH = headerH + bodyGap + mainBodyH + discursiveTotalH;

    // 4. Dimensionamento de página, cartões e caixa de fiduciais ArUco.
    late final double pageW;
    late final double pageH;
    late final double cardW;
    late final double cardH;
    late final List<MmRect> slots;
    late final MmRect fiducialBox;
    var maxOverflowMm = 0.0;

    if (isCompact) {
      final fidW = math.max(46.0, tightInnerW + 2 * innerPadX);
      final fidH = math.max(40.0, tightInnerH + 2 * innerPadY);
      cardW = fidW + 2 * fInset;
      cardH = fidH + 2 * fInset;
      pageW = cardW;
      pageH = cardH;
      slots = [MmRect(x: 0, y: 0, w: cardW, h: cardH)];
      fiducialBox = MmRect(x: fInset, y: fInset, w: fidW, h: fidH);
      if (cardW > 205.0) {
        maxOverflowMm = math.max(maxOverflowMm, cardW - 205.0);
      }
      if (cardH > 290.0) {
        maxOverflowMm = math.max(maxOverflowMm, cardH - 290.0);
      }
    } else {
      pageW = spec.page.effectiveWidthMm;
      pageH = spec.page.effectiveHeightMm;
      final margin = spec.page.outerMarginMm;
      final gap = spec.page.cardsPerPage > 1 ? spec.page.cutGapMm : 0.0;

      final int gridCols;
      final int gridRows;
      switch (spec.page.cardsPerPage) {
        case 4:
          gridCols = 2;
          gridRows = 2;
        case 2:
          gridCols = spec.page.orientation == PageOrientation.landscape ? 2 : 1;
          gridRows = spec.page.orientation == PageOrientation.landscape ? 1 : 2;
        default:
          gridCols = 1;
          gridRows = 1;
      }

      final usablePageW = pageW - 2 * margin - (gridCols - 1) * gap;
      final usablePageH = pageH - 2 * margin - (gridRows - 1) * gap;
      cardW = usablePageW / gridCols;
      cardH = usablePageH / gridRows;

      slots = [
        for (var r = 0; r < gridRows; r++)
          for (var c = 0; c < gridCols; c++)
            MmRect(
              x: margin + c * (cardW + gap),
              y: margin + r * (cardH + gap),
              w: cardW,
              h: cardH,
            ),
      ];

      final maxFidW = math.max(40.0, cardW - 2 * fInset);
      final maxFidH = math.max(40.0, cardH - 2 * fInset);
      final maxInnerW = maxFidW - 2 * innerPadX;
      final maxInnerH = maxFidH - 2 * innerPadY;

      if (tightInnerW > maxInnerW) {
        maxOverflowMm = math.max(maxOverflowMm, tightInnerW - maxInnerW);
      }
      if (tightInnerH > maxInnerH) {
        maxOverflowMm = math.max(maxOverflowMm, tightInnerH - maxInnerH);
      }

      if (spec.page.tightFiducials) {
        final fidW = math.max(46.0, math.min(maxFidW, tightInnerW + 2 * innerPadX));
        final fidH = math.max(40.0, math.min(maxFidH, tightInnerH + 2 * innerPadY));
        fiducialBox = MmRect(
          x: (cardW - fidW) / 2.0,
          y: fInset,
          w: fidW,
          h: fidH,
        );
      } else {
        fiducialBox = MmRect(x: fInset, y: fInset, w: maxFidW, h: maxFidH);
      }
    }

    // Área útil interna dentro dos 4 fiduciais.
    final innerLeft = fiducialBox.x + innerPadX;
    final innerRight = fiducialBox.right - innerPadX;
    final innerTop = fiducialBox.y + innerPadY;
    final innerBottom = fiducialBox.bottom - innerPadY;
    final innerW = innerRight - innerLeft;

    // QR Code posicionado no canto superior direito ou esquerdo dentro do miolo (quando habilitado).
    final qrLeft = spec.qr.position == 'topLeft'
        ? innerLeft
        : innerRight - qrSize;
    final qrRect = hasQr
        ? MmRect(x: qrLeft, y: innerTop, w: qrSize, h: qrSize)
        : MmRect(x: innerRight, y: innerTop, w: 0.0, h: 0.0);

    // Cabeçalho ao lado do QR Code (ou largura total quando QR desabilitado).
    final headerX = (hasQr && spec.qr.position == 'topLeft')
        ? qrRect.right + qrQuiet + 2.0
        : innerLeft;
    final headerW = hasQr
        ? math.max(12.0, innerW - qrSize - qrQuiet - 2.0)
        : innerW;
    final headerRect = MmRect(x: headerX, y: innerTop, w: headerW, h: headerH);

    final bodyTop = innerTop + headerH + bodyGap;
    final bodyBottom = innerBottom;
    final bodyAvailableH = math.max(10.0, bodyBottom - bodyTop);

    // Bloco opcional de bolhas de nº de chamada.
    var gridLeft = innerLeft;
    final gridRight = innerRight;
    MmRect? rollRect;
    final rollColumns = <PlacedRollColumn>[];

    if (hasRoll) {
      if (rollH > bodyAvailableH) {
        maxOverflowMm = math.max(maxOverflowMm, rollH - bodyAvailableH);
      }

      rollRect = MmRect(
        x: innerLeft,
        y: bodyTop,
        w: rollW,
        h: math.min(rollH, bodyAvailableH),
      );

      for (var d = 0; d < rollDigits; d++) {
        final colX = rollRect.x + 5.0 + d * rollColPitch + bubbleDrawW / 2.0;
        final bubbles = <PlacedBubble>[];
        for (var val = 0; val <= 9; val++) {
          final cy = rollRect.y + rollHeaderH + val * rollRowPitch + bubbleR;
          bubbles.add(
            PlacedBubble(
              value: val.toString(),
              cxMm: colX,
              cyMm: cy,
              radiusMm: bubbleR,
            ),
          );
        }
        rollColumns.add(PlacedRollColumn(digitIndex: d, bubbles: bubbles));
      }

      gridLeft = rollRect.right + rollGap;
    }

    final gridW = gridRight - gridLeft;
    if (gridW < 24.0) {
      maxOverflowMm = math.max(maxOverflowMm, 24.0 - gridW);
    }

    final qAreaBottom = bodyBottom - discursiveTotalH;
    final qAreaH = math.max(10.0, qAreaBottom - bodyTop);

    final sectionHeaders = <PlacedSectionHeader>[];
    final questionRows = <PlacedQuestionRow>[];
    final discursiveBlocks = <PlacedDiscursiveBlock>[];

    final uniformColW = (gridW - (safeTotalCols - 1) * colGapMm) / safeTotalCols;
    final packExactCols = tight && exactObjW <= gridW + 0.05;
    var cursorX = gridLeft;
    var maxObjBottom = bodyTop;

    for (final section in objectiveSections) {
      final secCols = section.columns.clamp(1, 4);
      final qCount = section.questionCount ?? 0;
      final startQ = section.startQuestionNumber ?? 1;
      final options = section.options ?? const ['A', 'B', 'C', 'D', 'E'];
      final perCol = (qCount / secCols).ceil();
      final neededColW = secNeededColWidths[section.id]!;
      final colW = isSchoolTable && !packExactCols
          ? uniformColW
          : (packExactCols ? neededColW : uniformColW);

      if (!packExactCols && neededColW > colW) {
        maxOverflowMm = math.max(maxOverflowMm, neededColW - colW);
      }

      final neededColH = sectionTitleH + optionHeaderH + perCol * rowPitch;
      if (neededColH > qAreaH) {
        maxOverflowMm = math.max(maxOverflowMm, neededColH - qAreaH);
      }

      for (var c = 0; c < secCols; c++) {
        final colX = cursorX;
        final firstOptCenter = isSchoolTable
            ? colX + labelAreaW + 2.0 + bubbleDrawW / 2.0
            : colX + labelAreaW + bubbleDrawW / 2.0;
        final optCenters = [
          for (var o = 0; o < options.length; o++)
            firstOptCenter + o * optPitch,
        ];

        sectionHeaders.add(
          PlacedSectionHeader(
            sectionId: section.id,
            title: c == 0 ? section.title : '',
            xMm: colX,
            yMm: bodyTop,
            widthMm: colW,
            showOptionHeaders: isSchoolTable ||
                spec.bubbleStyle.labelPlacement ==
                    BubbleLabelPlacement.columnHeader,
            options: options,
            optionCentersXMm: optCenters,
          ),
        );

        final qStartIdx = c * perCol;
        final qEndIdx = math.min(qCount, qStartIdx + perCol);
        for (var i = qStartIdx; i < qEndIdx; i++) {
          final rowInCol = i - qStartIdx;
          final qNum = startQ + i;
          final cy = isSchoolTable
              ? bodyTop + optionHeaderH + rowInCol * rowPitch + rowPitch / 2.0
              : bodyTop +
                  sectionTitleH +
                  optionHeaderH +
                  rowInCol * rowPitch +
                  bubbleR;
          maxObjBottom = math.max(
            maxObjBottom,
            isSchoolTable
                ? bodyTop + optionHeaderH + perCol * rowPitch
                : cy + bubbleR,
          );

          final bubbles = <PlacedBubble>[];
          for (var o = 0; o < options.length; o++) {
            bubbles.add(
              PlacedBubble(
                value: options[o],
                cxMm: optCenters[o],
                cyMm: cy,
                radiusMm: bubbleR,
              ),
            );
          }

          questionRows.add(
            PlacedQuestionRow(
              sectionId: section.id,
              questionNumber: qNum,
              labelXMm: colX,
              labelYMm: cy,
              bubbles: bubbles,
              rowIndexInColumn: rowInCol,
            ),
          );
        }

        cursorX += colW + colGapMm;
      }
    }

    final tableW = packExactCols
        ? math.max(exactObjW, cursorX - gridLeft - colGapMm)
        : gridW;
    final tableRect = isSchoolTable && objectiveSections.isNotEmpty
        ? MmRect(
            x: gridLeft,
            y: innerTop,
            w: tableW,
            h: headerH + optionHeaderH + maxRowsPerCol * rowPitch,
          )
        : null;
    final effectiveHeaderRect =
        (isSchoolTable && !hasQr && tableRect != null)
            ? MmRect(x: tableRect.x, y: innerTop, w: tableRect.w, h: headerH)
            : headerRect;

    // Posiciona blocos de nota discursiva logo abaixo das questões/matrícula no modo tight.
    final contentBottomY = math.max(
      maxObjBottom,
      hasRoll ? bodyTop + rollH : bodyTop,
    );
    var discCursorY = tight
        ? math.min(qAreaBottom, contentBottomY) + 2.0
        : qAreaBottom + 2.0;

    for (final sec in discursiveSections) {
      final cfg = sec.discursiveConfig;
      if (cfg == null) continue;
      final blockTop = discCursorY;
      final intCount = cfg.integerMax - cfg.integerMin + 1;
      final decCount = cfg.decimalValues.length;
      final neededDiscW = 14.0 + math.max(intCount, decCount) * optPitch;
      if (neededDiscW > gridW) {
        maxOverflowMm = math.max(maxOverflowMm, neededDiscW - gridW);
      }

      final intRowY = blockTop + 6.8 + bubbleR;
      final decRowY = intRowY + bubbleD + vGap;
      final intStartX = gridLeft + 13.0 + bubbleDrawW / 2.0;

      final intBubbles = <PlacedBubble>[
        for (var v = cfg.integerMin; v <= cfg.integerMax; v++)
          PlacedBubble(
            value: v.toString(),
            cxMm: intStartX + (v - cfg.integerMin) * optPitch,
            cyMm: intRowY,
            radiusMm: bubbleR,
          ),
      ];

      final decBubbles = <PlacedBubble>[
        for (var i = 0; i < cfg.decimalValues.length; i++)
          PlacedBubble(
            value: '.${(cfg.decimalValues[i] * 10).round()}',
            cxMm: intStartX + i * optPitch,
            cyMm: decRowY,
            radiusMm: bubbleR,
          ),
      ];

      discursiveBlocks.add(
        PlacedDiscursiveBlock(
          sectionId: sec.id,
          label: cfg.label,
          xMm: gridLeft,
          yMm: blockTop,
          widthMm: gridW,
          integerBubbles: intBubbles,
          decimalBubbles: decBubbles,
        ),
      );
      discCursorY += (bubbleD + vGap) * 2 + 10.5;
    }

    final hasOverflow = maxOverflowMm > 0.25;
    final suggestions = hasOverflow
        ? _buildSuggestions(spec, objectiveSections)
        : const <AutoFitSuggestion>[];

    // Normaliza todas as coordenadas relativas aos centros dos 4 fiduciais [0..1].
    NormalizedBubble normBubble(PlacedBubble b) => NormalizedBubble(
          value: b.value,
          cx: ((b.cxMm - fiducialBox.x) / fiducialBox.w).clamp(0.0, 1.0),
          cy: ((b.cyMm - fiducialBox.y) / fiducialBox.h).clamp(0.0, 1.0),
          r: (b.radiusMm / fiducialBox.w).clamp(0.001, 0.099),
        );

    final normQr = NormalizedRect(
      x: ((qrRect.x - fiducialBox.x) / fiducialBox.w).clamp(0.0, 1.0),
      y: ((qrRect.y - fiducialBox.y) / fiducialBox.h).clamp(0.0, 1.0),
      w: (qrRect.w / fiducialBox.w).clamp(0.01, 1.0),
      h: (qrRect.h / fiducialBox.h).clamp(0.01, 1.0),
    );

    final normRoll = rollColumns
        .map(
          (rc) => RollDigitGroup(
            digitIndex: rc.digitIndex,
            bubbles: rc.bubbles.map(normBubble).toList(),
          ),
        )
        .toList();

    final normGroups = <BubbleGroup>[
      for (final row in questionRows)
        BubbleGroup(
          sectionId: row.sectionId,
          kind: 'question',
          questionNumber: row.questionNumber,
          bubbles: row.bubbles.map(normBubble).toList(),
        ),
      for (final disc in discursiveBlocks) ...[
        BubbleGroup(
          sectionId: disc.sectionId,
          kind: 'discursive_integer',
          bubbles: disc.integerBubbles.map(normBubble).toList(),
        ),
        if (disc.decimalBubbles.length >= 2)
          BubbleGroup(
            sectionId: disc.sectionId,
            kind: 'discursive_decimal',
            bubbles: disc.decimalBubbles.map(normBubble).toList(),
          ),
      ],
    ];

    final computed = ComputedLayout(
      canonicalPxPerMm: canonicalPxPerMm,
      fiducialBoxWidthMm: fiducialBox.w,
      fiducialBoxHeightMm: fiducialBox.h,
      qrRegion: normQr,
      rollDigits: normRoll,
      bubbles: normGroups,
    );

    return LayoutCalculationResult(
      pageWidthMm: pageW,
      pageHeightMm: pageH,
      cardWidthMm: cardW,
      cardHeightMm: cardH,
      cardSlots: slots,
      fiducialBox: fiducialBox,
      qrRectMm: qrRect,
      headerRectMm: effectiveHeaderRect,
      contentTopMm: bodyTop,
      sectionHeaders: sectionHeaders,
      questionRows: questionRows,
      rollRectMm: rollRect,
      rollColumns: rollColumns,
      discursiveBlocks: discursiveBlocks,
      hasOverflow: hasOverflow,
      overflowMm: hasOverflow ? double.parse(maxOverflowMm.toStringAsFixed(1)) : 0.0,
      suggestions: suggestions,
      computedLayout: computed,
      warnings: warnings,
      effectiveFiducialSizeMm: fSize,
      tableRectMm: tableRect,
      tableBannerHeightMm: tableBannerH,
      tableSubHeaderHeightMm: isSchoolTable ? optionHeaderH : 0.0,
      tableLabelColWidthMm: isSchoolTable ? labelAreaW : 0.0,
      tableRowPitchMm: isSchoolTable ? rowPitch : 0.0,
      tableRowsPerColumn: isSchoolTable ? maxRowsPerCol : 0,
    );
  }

  static List<AutoFitSuggestion> _buildSuggestions(
    TemplateSpec spec,
    List<SectionSpec> objSections,
  ) {
    final list = <AutoFitSuggestion>[];

    // (a) Reduzir tamanho de bolha (G -> M -> P)
    if (spec.bubbleStyle.sizePreset != BubbleSizePreset.small) {
      final target = spec.bubbleStyle.sizePreset == BubbleSizePreset.large
          ? BubbleSizePreset.medium
          : BubbleSizePreset.small;
      list.add(
        AutoFitSuggestion(
          id: 'shrink_bubble_${target.code}',
          label: 'Reduzir bolha para ${target.code}',
          description:
              'Reduz diâmetro para ${target.diameterMm.toStringAsFixed(1)} mm.',
          apply: (cur) => cur.copyWith(
            bubbleStyle: cur.bubbleStyle.copyWith(sizePreset: target),
          ),
        ),
      );
    }

    // (b) Aumentar colunas na seção mais longa
    if (objSections.isNotEmpty) {
      final longest = [...objSections]
        ..sort((a, b) => (b.questionCount ?? 0).compareTo(a.questionCount ?? 0));
      final targetSec = longest.first;
      if (targetSec.columns < 4) {
        final nextCols = targetSec.columns + 1;
        list.add(
          AutoFitSuggestion(
            id: 'add_col_${targetSec.id}',
            label: '$nextCols colunas',
            description: 'Distribui melhor a altura disponível do cartão.',
            apply: (cur) => cur.copyWith(
              sections: cur.sections
                  .map(
                    (s) => s.id == targetSec.id
                        ? s.copyWith(columns: nextCols)
                        : s,
                  )
                  .toList(),
            ),
          ),
        );
      }
    }

    // (c) Compactar cabeçalho ou mover letras para o topo
    if (!spec.header.compact ||
        spec.bubbleStyle.labelPlacement == BubbleLabelPlacement.inside) {
      list.add(
        AutoFitSuggestion(
          id: 'compact_header',
          label: 'Compactar cabeçalho',
          description: 'Libera altura útil para mais questões.',
          apply: (cur) => cur.copyWith(
            header: cur.header.copyWith(compact: true, showInstructions: false),
            bubbleStyle: cur.bubbleStyle.copyWith(
              labelPlacement: BubbleLabelPlacement.columnHeader,
            ),
          ),
        ),
      );
    }

    // (d) Expandir cartão (4/A4 -> 2/A4 ou direto para 1/A4 em estouro vertical grande)
    if (spec.page.cardsPerPage > 1) {
      final targets = spec.page.cardsPerPage == 4 ? const [1] : const [1];
      for (final nextCards in targets) {
        list.add(
          AutoFitSuggestion(
            id: 'expand_page_$nextCards',
            label: 'Usar $nextCards por A4',
            description: 'Amplia a área útil mantendo bolhas confortáveis.',
            apply: (cur) => cur.copyWith(
              page: cur.page.copyWith(
                cardsPerPage: nextCards,
                cutLine: nextCards > 1,
                outerMarginMm: nextCards == 1 ? 10.0 : 8.0,
              ),
              fiducials: cur.fiducials.copyWith(
                sizeMm: nextCards == 1 ? 10.0 : 8.5,
                quietZoneMm: nextCards == 1 ? 3.0 : 2.8,
              ),
              qr: cur.qr.copyWith(
                sizeMm: nextCards == 1 ? 20.0 : 16.0,
              ),
            ),
          ),
        );
      }
    }

    return list;
  }
}
