import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/features/templates/domain/layout_calculator.dart';

void main() {
  const paths = [
    'schemas/examples/preset_10q_4up_preprinted.json',
    'schemas/examples/preset_20q_2up_misto_discursiva.json',
    'schemas/examples/preset_45q_1up_enem.json',
    'schemas/examples/preset_10q_compact_recorte.json',
    'schemas/examples/preset_10q_tabela_escolar.json',
  ];

  test('presets cabem sem overflow e normalizam bolhas em [0..1]', () {
    for (final path in paths) {
      final spec = TemplateSpec.fromJsonString(File(path).readAsStringSync());
      final result = LayoutCalculator.calculate(spec);

      expect(result.hasOverflow, isFalse, reason: '$path não deveria estourar (overflow=${result.overflowMm} mm)');
      expect(result.cardSlots.length, spec.page.cardsPerPage);
      expect(result.questionRows.length, spec.totalQuestionCount);

      final cl = result.computedLayout;
      expect(cl.qrRegion.x, inInclusiveRange(0.0, 1.0));
      expect(cl.qrRegion.y, inInclusiveRange(0.0, 1.0));
      for (final group in cl.bubbles) {
        for (final b in group.bubbles) {
          expect(b.cx, inInclusiveRange(0.0, 1.0));
          expect(b.cy, inInclusiveRange(0.0, 1.0));
          expect(b.r, greaterThan(0.0));
          expect(b.r, lessThan(0.1));
        }
      }
    }
  });

  test('modo Tabela escolar funciona em 2 colunas e 1 coluna com marcadores próximos', () {
    final table2 = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_tabela_escolar.json').readAsStringSync(),
    );
    expect(table2.header.isSchoolTable, isTrue);
    expect(table2.qr.enabled, isFalse);

    final layout2 = LayoutCalculator.calculate(table2);
    expect(layout2.hasOverflow, isFalse);
    expect(layout2.tableRectMm, isNotNull);
    expect(layout2.sectionHeaders.length, 2);
    expect(layout2.cardHeightMm, lessThan(60.0));
    final bottom2 = layout2.questionRows
        .expand((r) => r.bubbles)
        .map((b) => b.cyMm + b.radiusMm)
        .reduce((a, b) => a > b ? a : b);
    expect(layout2.fiducialBox.bottom - bottom2, lessThan(10.0));

    final table1 = table2.copyWith(
      sections: [table2.sections.first.copyWith(columns: 1)],
    );
    final layout1 = LayoutCalculator.calculate(table1);
    expect(layout1.hasOverflow, isFalse);
    expect(layout1.tableRectMm, isNotNull);
    expect(layout1.sectionHeaders.length, 1);
    expect(layout1.cardWidthMm, lessThan(layout2.cardWidthMm));
    expect(layout1.cardHeightMm, greaterThan(layout2.cardHeightMm));
    final bottom1 = layout1.questionRows
        .expand((r) => r.bubbles)
        .map((b) => b.cyMm + b.radiusMm)
        .reduce((a, b) => a > b ? a : b);
    expect(layout1.fiducialBox.bottom - bottom1, lessThan(10.0));
  });

  test('modo Recorte compacto e tightFiducials aproximam marcadores das bolhas', () {
    final compact = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_compact_recorte.json').readAsStringSync(),
    );
    expect(compact.page.isCompact, isTrue);
    final compactLayout = LayoutCalculator.calculate(compact);
    expect(compactLayout.hasOverflow, isFalse);
    expect(compactLayout.cardWidthMm, lessThan(85.0));
    expect(compactLayout.cardHeightMm, lessThan(72.0));

    final compactBottomBubble = compactLayout.questionRows
        .expand((r) => r.bubbles)
        .map((b) => b.cyMm + b.radiusMm)
        .reduce((a, b) => a > b ? a : b);
    final compactGapBottom = compactLayout.fiducialBox.bottom - compactBottomBubble;
    expect(compactGapBottom, lessThan(10.0), reason: 'Folga inferior compacta=$compactGapBottom mm');

    final a4FourUp = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
    final a4Layout = LayoutCalculator.calculate(a4FourUp);
    final a4BottomBubble = a4Layout.questionRows
        .expand((r) => r.bubbles)
        .map((b) => b.cyMm + b.radiusMm)
        .reduce((a, b) => a > b ? a : b);
    final a4GapBottom = a4Layout.fiducialBox.bottom - a4BottomBubble;
    expect(a4GapBottom, lessThan(10.0), reason: 'Folga inferior 4/A4=$a4GapBottom mm');
  });

  test('detecta overflow e oferece sugestões acionáveis de Auto-Fit', () {
    final base = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
    final overloaded = base.copyWith(
      bubbleStyle: base.bubbleStyle.copyWith(sizePreset: BubbleSizePreset.large),
      sections: [
        base.sections.first.copyWith(questionCount: 45, columns: 1),
      ],
    );

    final result = LayoutCalculator.calculate(overloaded);
    expect(result.hasOverflow, isTrue);
    expect(result.overflowMm, greaterThan(0));
    expect(result.suggestions, isNotEmpty);

    // Aplicar sugestão de expandir cartão reduz o estouro.
    final expanded = result.suggestions.last.apply(overloaded);
    final after = LayoutCalculator.calculate(expanded);
    expect(after.overflowMm, lessThan(result.overflowMm));
  });
}
