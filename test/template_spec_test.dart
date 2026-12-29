import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';

void main() {
  const paths = [
    'schemas/examples/preset_10q_4up_preprinted.json',
    'schemas/examples/preset_20q_2up_misto_discursiva.json',
    'schemas/examples/preset_45q_1up_enem.json',
    'schemas/examples/preset_10q_compact_recorte.json',
    'schemas/examples/preset_10q_tabela_escolar.json',
  ];

  test('carrega e faz round-trip dos presets JSON reais (A4, compacto e tabela)', () {
    for (final path in paths) {
      final raw = File(path).readAsStringSync();
      final spec = TemplateSpec.fromJsonString(raw);
      expect(spec.schemaVersion, '1.0');
      expect(spec.page.cardsPerPage, isIn([1, 2, 4]));
      expect(spec.totalQuestionCount, greaterThan(0));

      final roundTrip = TemplateSpec.fromJsonString(spec.toJsonString());
      expect(roundTrip.templateId, spec.templateId);
      expect(roundTrip.totalQuestionCount, spec.totalQuestionCount);
      expect(roundTrip.page.cardsPerPage, spec.page.cardsPerPage);
      expect(roundTrip.page.format, spec.page.format);
      expect(roundTrip.page.isCompact, spec.page.isCompact);
      expect(roundTrip.page.tightFiducials, spec.page.tightFiducials);
      expect(roundTrip.header.style, spec.header.style);
      expect(roundTrip.header.subjectLabel, spec.header.subjectLabel);
      expect(roundTrip.qr.enabled, spec.qr.enabled);
      expect(roundTrip.studentId.mode, spec.studentId.mode);
      expect(roundTrip.hasDiscursiveSection, spec.hasDiscursiveSection);
    }
  });
}
