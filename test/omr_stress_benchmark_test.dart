import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/classroom_models.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/features/scanner/engine/synthetic_sheet_renderer.dart';
import 'package:gabarito_ia/features/scanner/engine/vision_omr_engine.dart';

void main() {
  test('US-10: benchmark determinístico de 60 cartões (rotação, perspectiva, sombra, escala e conflitos)', () {
    const engine = VisionOmrEngine();
    final rng = math.Random(20261229);

    final spec4 = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
    final spec2 = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_20q_2up_misto_discursiva.json').readAsStringSync(),
    );
    final spec1 = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_45q_1up_enem.json').readAsStringSync(),
    );

    const rotations = [0, 90, 180, 270];
    const tilts = [0.0, 0.05, 0.07];
    const shadows = [0.0, 0.35, 0.45];
    const scales = [0.92, 1.0, 1.06];

    var validTotal = 0;
    var validCorrect = 0;
    var silentConflictErrors = 0;
    final conflictDetails = <String>[];
    var checkedRolls = 0;
    var correctRolls = 0;
    var checkedDiscursives = 0;
    var correctDiscursives = 0;

    void evaluateBatch({
      required TemplateSpec spec,
      required String label,
      required int count,
      required double pxPerMm,
      required int mcqCount,
      int vfCount = 0,
      bool hasRoll = false,
      int rollLen = 0,
      bool hasDiscursive = false,
    }) {
      for (var i = 0; i < count; i++) {
        final angle = rotations[i % rotations.length];
        final tilt = tilts[(i ~/ 2) % tilts.length];
        final shadow = shadows[i % shadows.length];
        final scale = scales[(i ~/ 3) % scales.length];

        final filled = <int, List<String>>{};
        final totalQ = mcqCount + vfCount;
        final doubleQ = (i % 5 == 0) ? (1 + (i % totalQ)) : null;
        final faintQ = (i % 4 == 0)
            ? (1 + ((i + 3) % totalQ) == doubleQ
                ? 1 + ((i + 4) % totalQ)
                : 1 + ((i + 3) % totalQ))
            : null;
        final blankQ = (i % 3 == 0)
            ? (1 + ((i + 5) % totalQ))
            : null;

        for (var q = 1; q <= totalQ; q++) {
          final isVf = q > mcqCount;
          final opts = isVf ? const ['V', 'F'] : const ['A', 'B', 'C', 'D', 'E'];
          if (q == doubleQ) {
            filled[q] = [opts[0], opts[opts.length - 1]];
          } else if (q == faintQ) {
            filled[q] = [opts[q % opts.length]];
          } else if (q == blankQ) {
            filled[q] = <String>[];
          } else {
            filled[q] = [opts[rng.nextInt(opts.length)]];
          }
        }

        String? expectedRoll;
        if (hasRoll) {
          expectedRoll = List.generate(rollLen, (_) => rng.nextInt(10)).join();
        }
        int? discInt;
        double? discDec;
        if (hasDiscursive) {
          discInt = i % 4;
          discDec = (i.isEven ? 0.5 : 0.0);
        }

        final image = SyntheticSheetRenderer.render(
          spec: spec,
          filledAnswers: filled,
          rollDigitsValue: expectedRoll,
          discursiveInteger: discInt,
          discursiveDecimal: discDec,
          rotationDegrees: angle,
          perspectiveTilt: tilt,
          diagonalShadowStrength: shadow,
          scaleFactor: scale,
          faintQuestionNumbers: faintQ != null ? {faintQ} : const {},
          faintMarkGray: 196,
          pxPerMm: pxPerMm,
        );

        final res = engine.processImage(
          image: image,
          spec: spec,
          includeRectifiedJpeg: false,
        );
        expect(res.markersDetected, 4, reason: '$label #$i ArUco');

        for (var q = 1; q <= totalQ; q++) {
          final read = res.answers[q];
          expect(read, isNotNull, reason: '$label #$i Q$q missing');
          if (q == doubleQ) {
            if (read!.state != BubbleReadState.multiple) {
              silentConflictErrors++;
              if (conflictDetails.length < 10) {
                conflictDetails.add(
                  '$label #$i Q$q expected=double(rot=$angle,tilt=$tilt,shadow=$shadow,scale=$scale) got=${read.state}',
                );
              }
            }
          } else if (q == faintQ) {
            if (read!.state != BubbleReadState.ambiguous &&
                read.state != BubbleReadState.multiple) {
              silentConflictErrors++;
              if (conflictDetails.length < 10) {
                conflictDetails.add(
                  '$label #$i Q$q expected=faint(rot=$angle,tilt=$tilt,shadow=$shadow,scale=$scale) got=${read.state}',
                );
              }
            }
          } else if (q == blankQ) {
            validTotal++;
            if (read!.state == BubbleReadState.blank) validCorrect++;
          } else {
            validTotal++;
            if (read!.state == BubbleReadState.marked &&
                read.selected.length == 1 &&
                read.selected.first == filled[q]!.first) {
              validCorrect++;
            }
          }
        }

        if (expectedRoll != null) {
          checkedRolls++;
          if (res.detectedRoll == expectedRoll) correctRolls++;
        }
        if (hasDiscursive) {
          checkedDiscursives++;
          final expectedDisc = (discInt ?? 0) + (discDec ?? 0.0);
          if ((res.discursiveScore - expectedDisc).abs() < 0.001) {
            correctDiscursives++;
          }
        }
      }
    }

    evaluateBatch(
      spec: spec4,
      label: '4/A4',
      count: 20,
      pxPerMm: 5.0,
      mcqCount: 10,
    );
    evaluateBatch(
      spec: spec2,
      label: '2/A4',
      count: 20,
      pxPerMm: 5.0,
      mcqCount: 15,
      vfCount: 5,
      hasRoll: true,
      rollLen: 2,
      hasDiscursive: true,
    );
    evaluateBatch(
      spec: spec1,
      label: '1/A4',
      count: 20,
      pxPerMm: 4.5,
      mcqCount: 45,
      hasRoll: true,
      rollLen: 4,
    );

    final validAccuracy = validCorrect / validTotal;
    expect(
      validAccuracy,
      greaterThanOrEqualTo(0.995),
      reason: 'Acurácia válida: ${(validAccuracy * 100).toStringAsFixed(2)}% ($validCorrect/$validTotal)',
    );
    expect(
      silentConflictErrors,
      0,
      reason: 'Conflitos silenciosos detectados: $silentConflictErrors | ${conflictDetails.join('; ')}',
    );
    expect(correctRolls, checkedRolls, reason: 'Matrículas: $correctRolls/$checkedRolls');
    expect(
      correctDiscursives,
      checkedDiscursives,
      reason: 'Discursivas: $correctDiscursives/$checkedDiscursives',
    );
  });
}
