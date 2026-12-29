import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/classroom_models.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/features/scanner/engine/omr_engine.dart';
import 'package:gabarito_ia/features/scanner/engine/synthetic_sheet_renderer.dart';
import 'package:gabarito_ia/features/scanner/engine/vision_omr_engine.dart';

void main() {
  const engine = VisionOmrEngine();

  TemplateSpec loadPreset(String file) => TemplateSpec.fromJsonString(
        File('schemas/examples/$file').readAsStringSync(),
      );

  test('CV-01: lê 1/A4, 2/A4 (matrícula + discursiva) e 4/A4 com 100% de acurácia', () {
    // 4/A4 — 10 questões
    final spec4 = loadPreset('preset_10q_4up_preprinted.json');
    final ans4 = {
      for (var q = 1; q <= 10; q++) q: [['A', 'B', 'C', 'D', 'E'][q % 5]],
    };
    final img4 = SyntheticSheetRenderer.render(spec: spec4, filledAnswers: ans4);
    final res4 = engine.processImage(image: img4, spec: spec4);
    expect(res4.markersDetected, 4);
    for (final e in ans4.entries) {
      expect(res4.answers[e.key]?.state, BubbleReadState.marked, reason: '4/A4 Q${e.key}');
      expect(res4.answers[e.key]?.selected, e.value, reason: '4/A4 Q${e.key}');
    }

    // 2/A4 — 15 A-E + 5 V/F + roll_bubbles (14) + discursiva (2.5)
    final spec2 = loadPreset('preset_20q_2up_misto_discursiva.json');
    final ans2 = {
      for (var q = 1; q <= 15; q++) q: [['A', 'B', 'C', 'D', 'E'][(q + 1) % 5]],
      for (var q = 16; q <= 20; q++) q: [q.isEven ? 'V' : 'F'],
    };
    final img2 = SyntheticSheetRenderer.render(
      spec: spec2,
      filledAnswers: ans2,
      rollDigitsValue: '14',
      discursiveInteger: 2,
      discursiveDecimal: 0.5,
    );
    final res2 = engine.processImage(image: img2, spec: spec2);
    expect(res2.detectedRoll, '14');
    expect(res2.discursiveScore, 2.5);
    for (final e in ans2.entries) {
      expect(res2.answers[e.key]?.state, BubbleReadState.marked, reason: '2/A4 Q${e.key}');
      expect(res2.answers[e.key]?.selected, e.value, reason: '2/A4 Q${e.key}');
    }

    // 1/A4 — 45 questões estilo ENEM
    final spec1 = loadPreset('preset_45q_1up_enem.json');
    final ans1 = {
      for (var q = 1; q <= 45; q++) q: [['A', 'B', 'C', 'D', 'E'][(q + 2) % 5]],
    };
    final img1 = SyntheticSheetRenderer.render(
      spec: spec1,
      filledAnswers: ans1,
      rollDigitsValue: '0427',
      pxPerMm: 4.5,
    );
    final res1 = engine.processImage(image: img1, spec: spec1);
    expect(res1.detectedRoll, '0427');
    for (final e in ans1.entries) {
      expect(res1.answers[e.key]?.state, BubbleReadState.marked, reason: '1/A4 Q${e.key}');
      expect(res1.answers[e.key]?.selected, e.value, reason: '1/A4 Q${e.key}');
    }
  });

  test('CV-02: homografia corrige inclinação de perspectiva', () {
    final spec = loadPreset('preset_10q_4up_preprinted.json');
    final ans = {
      for (var q = 1; q <= 10; q++) q: [['A', 'B', 'C', 'D', 'E'][q % 5]],
    };
    final tilted = SyntheticSheetRenderer.render(
      spec: spec,
      filledAnswers: ans,
      perspectiveTilt: 0.08,
    );
    final res = engine.processImage(image: tilted, spec: spec);
    for (final e in ans.entries) {
      expect(res.answers[e.key]?.state, BubbleReadState.marked);
      expect(res.answers[e.key]?.selected, e.value);
    }
  });

  test('CV-03: IDs ArUco orientam folha girada 180° e 90° automaticamente', () {
    final spec = loadPreset('preset_10q_4up_preprinted.json');
    final ans = {
      for (var q = 1; q <= 10; q++) q: [['A', 'B', 'C', 'D', 'E'][q % 5]],
    };
    for (final angle in [180, 90]) {
      final rotated = SyntheticSheetRenderer.render(
        spec: spec,
        filledAnswers: ans,
        rotationDegrees: angle,
      );
      final res = engine.processImage(image: rotated, spec: spec);
      for (final e in ans.entries) {
        expect(res.answers[e.key]?.state, BubbleReadState.marked, reason: 'angle=$angle Q${e.key}');
        expect(res.answers[e.key]?.selected, e.value, reason: 'angle=$angle Q${e.key}');
      }
    }
  });

  test('CV-04: tolera escala de impressão 92% (Ajustar à página)', () {
    final spec = loadPreset('preset_10q_4up_preprinted.json');
    final ans = {
      for (var q = 1; q <= 10; q++) q: [['A', 'B', 'C', 'D', 'E'][q % 5]],
    };
    final scaled = SyntheticSheetRenderer.render(
      spec: spec,
      filledAnswers: ans,
      scaleFactor: 0.92,
    );
    final res = engine.processImage(image: scaled, spec: spec);
    for (final e in ans.entries) {
      expect(res.answers[e.key]?.state, BubbleReadState.marked);
      expect(res.answers[e.key]?.selected, e.value);
    }
  });

  test('CV-07: normalização compensa sombra diagonal forte (0.48)', () {
    final spec = loadPreset('preset_10q_4up_preprinted.json');
    final ans = {
      for (var q = 1; q <= 10; q++) q: [['A', 'B', 'C', 'D', 'E'][q % 5]],
    };
    final shadowed = SyntheticSheetRenderer.render(
      spec: spec,
      filledAnswers: ans,
      diagonalShadowStrength: 0.48,
    );
    final res = engine.processImage(image: shadowed, spec: spec);
    for (final e in ans.entries) {
      expect(res.answers[e.key]?.state, BubbleReadState.marked, reason: 'shadow Q${e.key}');
      expect(res.answers[e.key]?.selected, e.value, reason: 'shadow Q${e.key}');
    }
  });

  test('CV-09: rejeita imagem borrada via variância Laplaciana', () {
    final spec = loadPreset('preset_10q_4up_preprinted.json');
    final blurred = SyntheticSheetRenderer.render(
      spec: spec,
      filledAnswers: const {1: ['A']},
      blurRadius: 6,
    );
    expect(
      () => engine.processImage(image: blurred, spec: spec, laplacianMinVar: 120.0),
      throwsA(isA<BlurryImageException>()),
    );
  });

  test('CV-14 / CV-15: detecta dupla marcação (MULTIPLE) e lápis fraco (AMBIGUOUS)', () {
    final spec = loadPreset('preset_10q_4up_preprinted.json');
    final ans = {
      for (var q = 1; q <= 10; q++) q: [['A', 'B', 'C', 'D', 'E'][q % 5]],
      3: ['A', 'D'], // dupla marcação
      5: ['C'], // lápis fraco
      8: <String>[], // em branco
    };
    final image = SyntheticSheetRenderer.render(
      spec: spec,
      filledAnswers: ans,
      faintQuestionNumbers: const {5},
      faintMarkGray: 196,
    );
    final res = engine.processImage(image: image, spec: spec);

    expect(res.answers[3]?.state, BubbleReadState.multiple);
    expect(res.answers[3]?.selected, containsAll(['A', 'D']));
    expect(res.answers[5]?.state, BubbleReadState.ambiguous);
    expect(res.answers[8]?.state, BubbleReadState.blank);
    expect(res.hasConflicts, isTrue);
  });

  test('CV-06: decodifica QR Code real dos pixels (4/A4, 2/A4, 1/A4) com rotação 180°, perspectiva e sombra', () {
    const rawQr = 'v1|EXAM1234|HASH99|B|017';
    final presets = [
      ('4/A4', 'preset_10q_4up_preprinted.json', 6.0),
      ('2/A4', 'preset_20q_2up_misto_discursiva.json', 6.0),
      ('1/A4', 'preset_45q_1up_enem.json', 4.5),
    ];

    for (final (label, file, pxPerMm) in presets) {
      final spec = loadPreset(file);
      final image = SyntheticSheetRenderer.render(
        spec: spec,
        filledAnswers: const {1: ['A'], 2: ['C']},
        qrPayloadRaw: rawQr,
        rotationDegrees: 180,
        perspectiveTilt: 0.05,
        diagonalShadowStrength: 0.35,
        pxPerMm: pxPerMm,
      );
      final res = engine.processImage(
        image: image,
        spec: spec,
        qrPayload: null,
        includeRectifiedJpeg: false,
      );
      expect(res.qrPayload, isNotNull, reason: '$label QR decode returned null');
      expect(res.qrPayload!.examId8, 'EXAM1234', reason: label);
      expect(res.qrPayload!.tplHash6, 'HASH99', reason: label);
      expect(res.qrPayload!.paperSet, 'B', reason: label);
      expect(res.qrPayload!.studentRef, '017', reason: label);
    }
  });

  test('CV-COMPACT: lê bloco compacto (colar na prova) com QR real, rotação 180°, perspectiva e sombra', () {
    final spec = loadPreset('preset_10q_compact_recorte.json');
    final ans = {
      for (var q = 1; q <= 10; q++) q: [['A', 'B', 'C', 'D', 'E'][(q + 3) % 5]],
    };
    const rawQr = 'v1|COMP1234|HASH01|A|';
    final image = SyntheticSheetRenderer.render(
      spec: spec,
      filledAnswers: ans,
      qrPayloadRaw: rawQr,
      rotationDegrees: 180,
      perspectiveTilt: 0.06,
      diagonalShadowStrength: 0.40,
      pxPerMm: 8.0,
    );
    final res = engine.processImage(
      image: image,
      spec: spec,
      qrPayload: null,
      includeRectifiedJpeg: false,
    );

    expect(res.markersDetected, 4);
    expect(res.qrPayload, isNotNull, reason: 'Compact QR decode returned null');
    expect(res.qrPayload!.examId8, 'COMP1234');
    expect(res.qrPayload!.tplHash6, 'HASH01');
    expect(res.qrPayload!.paperSet, 'A');
    for (final e in ans.entries) {
      expect(res.answers[e.key]?.state, BubbleReadState.marked, reason: 'compact Q${e.key}');
      expect(res.answers[e.key]?.selected, e.value, reason: 'compact Q${e.key}');
    }
  });

  test('CV-TABLE: lê Tabela escolar (2 colunas e 1 coluna) sem QR com rotação 180°, perspectiva e sombra', () {
    final table2 = loadPreset('preset_10q_tabela_escolar.json');
    final table1 = table2.copyWith(
      sections: [table2.sections.first.copyWith(columns: 1)],
    );
    final ans = {
      for (var q = 1; q <= 10; q++) q: [['A', 'B', 'C', 'D', 'E'][(q + 1) % 5]],
    };

    for (final (label, spec) in [('2 colunas', table2), ('1 coluna', table1)]) {
      expect(spec.qr.enabled, isFalse, reason: label);
      final image = SyntheticSheetRenderer.render(
        spec: spec,
        filledAnswers: ans,
        rotationDegrees: 180,
        perspectiveTilt: 0.06,
        diagonalShadowStrength: 0.40,
        pxPerMm: 8.0,
      );
      final res = engine.processImage(
        image: image,
        spec: spec,
        qrPayload: null,
        includeRectifiedJpeg: false,
      );

      expect(res.markersDetected, 4, reason: label);
      expect(res.qrPayload, isNull, reason: label);
      for (final e in ans.entries) {
        expect(res.answers[e.key]?.state, BubbleReadState.marked, reason: '$label Q${e.key}');
        expect(res.answers[e.key]?.selected, e.value, reason: '$label Q${e.key}');
      }
    }
  });

  test('detectQuickLock detecta 4 marcadores nítidos e rejeita frame em branco', () {
    final spec = loadPreset('preset_10q_4up_preprinted.json');
    final image = SyntheticSheetRenderer.render(
      spec: spec,
      filledAnswers: const {1: ['A']},
      pxPerMm: 5.0,
    );
    final yPlane = Uint8List(image.width * image.height);
    var idx = 0;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final px = image.getPixel(x, y);
        yPlane[idx++] = (0.299 * px.r + 0.587 * px.g + 0.114 * px.b)
            .round()
            .clamp(0, 255);
      }
    }

    final locked = VisionOmrEngine.detectQuickLock(
      yPlane,
      image.width,
      image.height,
    );
    expect(locked.markersDetected, 4);
    expect(locked.isSharp, isTrue);
    expect(locked.isLocked, isTrue);
    expect(locked.markerCenters.length, 4);

    final whiteFrame = Uint8List(320 * 240)..fillRange(0, 320 * 240, 250);
    final blank = VisionOmrEngine.detectQuickLock(whiteFrame, 320, 240);
    expect(blank.markersDetected, 0);
    expect(blank.isLocked, isFalse);
  });
}
