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
  });

  final String sectionId;
  final int questionNumber;
  final double labelXMm;
  final double labelYMm;
  final List<PlacedBubble> bubbles;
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
    final pageW = spec.page.effectiveWidthMm;
    final pageH = spec.page.effectiveHeightMm;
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
    final cardW = usablePageW / gridCols;
    final cardH = usablePageH / gridRows;

    final slots = <MmRect>[];
    for (var r = 0; r < gridRows; r++) {
      for (var c = 0; c < gridCols; c++) {
        slots.add(
          MmRect(
            x: margin + c * (cardW + gap),
            y: margin + r * (cardH + gap),
            w: cardW,
            h: cardH,
          ),
        );
      }
    }

    // Fiduciais ArUco nas 4 extremidades com quiet zone preservada.
    final fSize = spec.fiducials.sizeMm;
    final fQuiet = spec.fiducials.quietZoneMm;
    final fInset = fQuiet + fSize / 2.0;

    final fiducialBox = MmRect(
      x: fInset,
      y: fInset,
      w: math.max(40.0, cardW - 2 * fInset),
      h: math.max(40.0, cardH - 2 * fInset),
    );

    // Área útil interna dentro dos 4 fiduciais.
    final innerPadX = fSize / 2.0 + math.max(2.0, fQuiet * 0.8);
    final innerPadY = fSize / 2.0 + math.max(2.0, fQuiet * 0.8);
    final innerLeft = fiducialBox.x + innerPadX;
    final innerRight = fiducialBox.right - innerPadX;
    final innerTop = fiducialBox.y + innerPadY;
    final innerBottom = fiducialBox.bottom - innerPadY;
    final innerW = innerRight - innerLeft;

    // QR Code posicionado no canto superior direito ou esquerdo dentro do miolo.
    final qrSize = math.min(spec.qr.sizeMm, spec.page.cardsPerPage == 4 ? 15.0 : 22.0);
    final qrQuiet = spec.qr.quietZoneMm;
    final qrLeft = spec.qr.position == 'topLeft'
        ? innerLeft
        : innerRight - qrSize;
    final qrRect = MmRect(x: qrLeft, y: innerTop, w: qrSize, h: qrSize);

    // Cabeçalho ao lado do QR Code.
    final compact = spec.header.compact || spec.page.cardsPerPage >= 2;
    final minHeaderH = spec.page.cardsPerPage == 4
        ? 13.0
        : (spec.page.cardsPerPage == 2 ? 17.5 : 22.0);
    final extraFieldH = compact
        ? 0.0
        : (spec.header.fields.length >= 4
            ? 6.0
            : (spec.header.fields.length >= 2 ? 3.5 : 0.0));
    final instrH = spec.header.showInstructions ? (compact ? 3.2 : 5.5) : 0.0;
    final headerH = math.max(qrSize + qrQuiet * 0.5, minHeaderH + extraFieldH + instrH);

    final headerX = spec.qr.position == 'topLeft'
        ? qrRect.right + qrQuiet + 2.0
        : innerLeft;
    final headerW = math.max(20.0, innerW - qrSize - qrQuiet - 2.0);
    final headerRect = MmRect(x: headerX, y: innerTop, w: headerW, h: headerH);

    final bodyTop = innerTop + headerH + (compact ? 2.2 : 3.8);
    final bodyBottom = innerBottom;
    final bodyAvailableH = math.max(10.0, bodyBottom - bodyTop);

    // Bloco opcional de bolhas de nº de chamada.
    final bubbleD = spec.bubbleStyle.diameterMm;
    final bubbleR = bubbleD / 2.0;
    final hGap = spec.bubbleStyle.minHorizontalGapMm;
    final vGap = spec.bubbleStyle.minVerticalGapMm;
    final isOval = spec.bubbleStyle.shape == BubbleShape.oval;
    final bubbleDrawW = isOval ? bubbleD * 1.2 : bubbleD;

    var gridLeft = innerLeft;
    final gridRight = innerRight;
    MmRect? rollRect;
    final rollColumns = <PlacedRollColumn>[];
    var maxOverflowMm = 0.0;
    final warnings = <String>[];

    if (spec.studentId.mode == StudentIdMode.rollBubbles) {
      final digits = (spec.studentId.rollDigits ?? 2).clamp(1, 6);
      final colPitch = bubbleDrawW + math.max(0.8, hGap * 0.75);
      final rowPitch = bubbleD + math.max(0.8, vGap * 0.75);
      final rollW = digits * colPitch + 6.5;
      final rollHeaderH = compact ? 5.5 : 7.5;
      final rollH = rollHeaderH + 10 * rowPitch + 2.0;

      if (spec.page.cardsPerPage == 4) {
        // Em 4/A4, matrícula lateral ocupa boa parte da largura.
        warnings.add('Modo pré-identificado (QR) economiza espaço em 4 por A4.');
      }

      if (rollH > bodyAvailableH) {
        maxOverflowMm = math.max(maxOverflowMm, rollH - bodyAvailableH);
      }

      rollRect = MmRect(
        x: innerLeft,
        y: bodyTop,
        w: rollW,
        h: math.min(rollH, bodyAvailableH),
      );

      for (var d = 0; d < digits; d++) {
        final colX = rollRect.x + 5.0 + d * colPitch + bubbleDrawW / 2.0;
        final bubbles = <PlacedBubble>[];
        for (var val = 0; val <= 9; val++) {
          final cy = rollRect.y + rollHeaderH + val * rowPitch + bubbleR;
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

      gridLeft = rollRect.right + (compact ? 2.5 : 3.5);
    }

    final gridW = gridRight - gridLeft;
    if (gridW < 28.0) {
      maxOverflowMm = math.max(maxOverflowMm, 28.0 - gridW);
    }

    // Distribui as seções em fluxo vertical/colunar dentro de [gridLeft..gridRight].
    final sectionHeaders = <PlacedSectionHeader>[];
    final questionRows = <PlacedQuestionRow>[];
    final discursiveBlocks = <PlacedDiscursiveBlock>[];

    final objectiveSections =
        spec.sections.where((s) => s.isObjective).toList();
    final discursiveSections =
        spec.sections.where((s) => s.type == SectionType.discursiveScore).toList();

    // Reserva espaço inferior para blocos de nota discursiva.
    var discursiveTotalH = 0.0;
    if (discursiveSections.isNotEmpty) {
      for (final _ in discursiveSections) {
        discursiveTotalH += (bubbleD + vGap) * 2 + 10.5;
      }
      discursiveTotalH += 2.0;
    }

    final qAreaBottom = bodyBottom - discursiveTotalH;
    final qAreaH = math.max(10.0, qAreaBottom - bodyTop);

    // Calcula número total de colunas visuais das seções objetivas.
    final totalObjCols = objectiveSections.fold<int>(
      0,
      (sum, s) => sum + s.columns.clamp(1, 4),
    );
    final safeTotalCols = math.max(1, totalObjCols);
    final colGapMm = spec.page.cardsPerPage == 4 ? 2.5 : 3.2;
    final colW = (gridW - (safeTotalCols - 1) * colGapMm) / safeTotalCols;

    final rowPitch = bubbleD + vGap;
    final optPitch = bubbleDrawW + hGap;
    final sectionTitleH = compact ? 4.8 : 5.8;
    final optionHeaderH =
        spec.bubbleStyle.labelPlacement == BubbleLabelPlacement.columnHeader
            ? (compact ? 3.5 : 4.2)
            : 0.0;
    final labelAreaW = spec.page.cardsPerPage == 4 ? 5.2 : 5.6;

    var currentColIndex = 0;

    for (final section in objectiveSections) {
      final secCols = section.columns.clamp(1, 4);
      final qCount = section.questionCount ?? 0;
      final startQ = section.startQuestionNumber ?? 1;
      final options = section.options ?? const ['A', 'B', 'C', 'D', 'E'];
      final perCol = (qCount / secCols).ceil();

      // Checa largura mínima necessária para as bolhas da seção nesta coluna.
      final neededColW = labelAreaW + options.length * optPitch - hGap + 1.0;
      if (neededColW > colW) {
        maxOverflowMm = math.max(maxOverflowMm, neededColW - colW);
      }

      // Checa altura necessária para a coluna mais cheia da seção.
      final neededColH = sectionTitleH + optionHeaderH + perCol * rowPitch;
      if (neededColH > qAreaH) {
        maxOverflowMm = math.max(maxOverflowMm, neededColH - qAreaH);
      }

      for (var c = 0; c < secCols; c++) {
        final colX = gridLeft + (currentColIndex + c) * (colW + colGapMm);
        final firstOptCenter = colX + labelAreaW + bubbleDrawW / 2.0;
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
            showOptionHeaders:
                spec.bubbleStyle.labelPlacement == BubbleLabelPlacement.columnHeader,
            options: options,
            optionCentersXMm: optCenters,
          ),
        );

        final qStartIdx = c * perCol;
        final qEndIdx = math.min(qCount, qStartIdx + perCol);
        for (var i = qStartIdx; i < qEndIdx; i++) {
          final rowInCol = i - qStartIdx;
          final qNum = startQ + i;
          final cy = bodyTop + sectionTitleH + optionHeaderH + rowInCol * rowPitch + bubbleR;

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
            ),
          );
        }
      }

      currentColIndex += secCols;
    }

    // Posiciona blocos de nota discursiva na faixa inferior reservada.
    var discCursorY = qAreaBottom + 2.0;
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
      headerRectMm: headerRect,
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
