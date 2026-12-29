import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/classroom_models.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/features/scanner/engine/qr_payload_codec.dart';
import 'package:gabarito_ia/features/templates/pdf/aruco_renderer.dart';
import 'package:gabarito_ia/features/templates/pdf/pdf_sheet_generator.dart';

void main() {
  test('QrPayloadCodec faz encode/decode estrito', () {
    final encoded = QrPayloadCodec.encode(
      examId8: 'a9f31c02',
      tplHash6: '7b4e11',
      paperSet: 'B',
      studentRef: '017',
    );
    expect(encoded, 'v1|a9f31c02|7b4e11|B|017');

    final decoded = QrPayloadCodec.tryDecode(encoded);
    expect(decoded, isNotNull);
    expect(decoded!.paperSet, 'B');
    expect(decoded.studentRef, '017');
    expect(decoded.hasPreprintedStudent, isTrue);

    expect(QrPayloadCodec.tryDecode('invalid|payload'), isNull);
  });

  test('ArucoRenderer fornece 4 matrizes DICT_4X4_50 e identifica rotações + 1 bit', () {
    List<List<int>> rotateCw(List<List<int>> m) {
      final n = m.length;
      return List.generate(n, (r) => List.generate(n, (c) => m[n - 1 - c][r]));
    }

    final serialized = <String>{};
    for (var id = 0; id < 4; id++) {
      final m = ArucoRenderer.matrixFor(id);
      expect(m.length, 6);
      for (var r = 0; r < 6; r++) {
        expect(m[r].length, 6);
        expect(m[r][0], 1);
        expect(m[r][5], 1);
      }
      for (var c = 0; c < 6; c++) {
        expect(m[0][c], 1);
        expect(m[5][c], 1);
      }
      serialized.add(m.expand((e) => e).join());

      // Identifica corretamente nas 4 rotações (0°, 90°, 180°, 270°).
      var rotated = m;
      for (var rot = 0; rot < 4; rot++) {
        final match = ArucoRenderer.identifyMarker(rotated);
        expect(match, isNotNull, reason: 'ID $id rot=$rot não reconhecido');
        expect(match!.id, id);
        expect(match.hammingDistance, 0);
        rotated = rotateCw(rotated);
      }

      // Tolerância de 1 bit corrompido no miolo.
      final noisy = [for (final row in m) [...row]];
      noisy[2][2] = 1 - noisy[2][2];
      final noisyMatch = ArucoRenderer.identifyMarker(noisy, maxCorrectionBits: 1);
      expect(noisyMatch, isNotNull);
      expect(noisyMatch!.id, id);
      expect(noisyMatch.hammingDistance, 1);
    }
    expect(serialized.length, 4);
  });

  test('PdfSheetGenerator gera PDF vetorial válido (%PDF-) para todos os presets (A4 e compacto)', () async {
    final students = [
      for (var i = 1; i <= 6; i++)
        Student(
          id: 's$i',
          classId: 'c1',
          rollNumber: i,
          studentRef: i.toString().padLeft(3, '0'),
          name: 'Aluno Teste $i',
        ),
    ];

    const paths = [
      'schemas/examples/preset_10q_4up_preprinted.json',
      'schemas/examples/preset_20q_2up_misto_discursiva.json',
      'schemas/examples/preset_45q_1up_enem.json',
      'schemas/examples/preset_10q_compact_recorte.json',
      'schemas/examples/preset_10q_tabela_escolar.json',
    ];

    for (final path in paths) {
      final spec = TemplateSpec.fromJsonString(File(path).readAsStringSync());
      final bytes = await PdfSheetGenerator.generate(
        spec: spec,
        examCode8: 'a1b2c3d4',
        tplHash6: QrPayloadCodec.computeTemplateHash6(spec.toJsonString()),
        examTitle: 'Prova de Teste',
        schoolName: 'Escola Modelo',
        subject: 'Matemática',
        className: '9º Ano B',
        preprintedStudents: students,
      );
      expect(bytes.length, greaterThan(1000));
      final header = ascii.decode(bytes.sublist(0, 5));
      expect(header, '%PDF-');
    }

    // Variante de 1 coluna da Tabela escolar.
    final table2 = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_tabela_escolar.json').readAsStringSync(),
    );
    final table1 = table2.copyWith(
      sections: [table2.sections.first.copyWith(columns: 1)],
    );
    final bytes1 = await PdfSheetGenerator.generate(
      spec: table1,
      examCode8: 'a1b2c3d4',
      tplHash6: QrPayloadCodec.computeTemplateHash6(table1.toJsonString()),
      examTitle: 'Prova de Teste',
      schoolName: 'Escola Modelo',
      subject: 'Português',
      className: '9º Ano B',
    );
    expect(bytes1.length, greaterThan(1000));
    expect(ascii.decode(bytes1.sublist(0, 5)), '%PDF-');
  });
}
