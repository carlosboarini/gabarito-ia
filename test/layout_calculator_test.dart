import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/features/templates/domain/layout_calculator.dart';

void main() {
  const paths = [
    'schemas/examples/preset_10q_4up_preprinted.json',
    'schemas/examples/preset_20q_2up_misto_discursiva.json',
    'schemas/examples/preset_45q_1up_enem.json',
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
