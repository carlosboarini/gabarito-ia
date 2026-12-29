import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/classroom_models.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/core/utils/item_analysis.dart';
import 'package:gabarito_ia/core/utils/score_calculator.dart';

void main() {
  test('ScoreCalculator calcula acerto, erro, dupla, branco, discursiva e anulada', () {
    const defaults = GradingDefaults(
      defaultWeightCorrect: 2.0,
      defaultWeightWrong: -0.5,
      defaultWeightBlank: 0.0,
      roundingDecimals: 2,
    );

    final keys = [
      const AnswerKeyItem(
        examId: 'e1',
        questionNumber: 1,
        sectionId: 's1',
        correctOptions: ['A'],
        weightCorrect: 2.0,
        weightWrong: -0.5,
      ),
      const AnswerKeyItem(
        examId: 'e1',
        questionNumber: 2,
        sectionId: 's1',
        correctOptions: ['B'],
        weightCorrect: 2.0,
        weightWrong: -0.5,
      ),
      const AnswerKeyItem(
        examId: 'e1',
        questionNumber: 3,
        sectionId: 's1',
        correctOptions: ['C'],
        weightCorrect: 2.0,
        weightWrong: -0.5,
        isAnnulled: true,
      ),
      const AnswerKeyItem(
        examId: 'e1',
        questionNumber: 4,
        sectionId: 's1',
        correctOptions: ['D'],
        weightCorrect: 2.0,
        weightWrong: -0.5,
      ),
    ];

    final answers = {
      1: const QuestionReadResult(
          state: BubbleReadState.marked, selected: ['A'], confidence: 0.95),
      2: const QuestionReadResult(
          state: BubbleReadState.multiple, selected: ['B', 'C'], confidence: 0.3),
      3: const QuestionReadResult(
          state: BubbleReadState.blank, selected: [], confidence: 0.9),
      4: const QuestionReadResult(
          state: BubbleReadState.blank, selected: [], confidence: 0.9),
    };

    final bd = ScoreCalculator.calculate(
      answers: answers,
      answerKey: keys,
      discursiveScore: 1.5,
      gradingDefaults: defaults,
    );

    expect(bd.correctCount, 1);
    expect(bd.wrongCount, 1);
    expect(bd.annulledCount, 1);
    expect(bd.blankCount, 1);
    expect(bd.objectiveScore, 3.5); // 2.0 - 0.5 + 2.0 + 0.0
    expect(bd.totalScore, 5.0);
  });

  test('ItemAnalysis calcula discriminação de Kelley quando N >= 10 e N/A quando N < 10', () {
    final spec = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
    final keys = [
      for (var i = 1; i <= 10; i++)
        AnswerKeyItem(
          examId: 'e1',
          questionNumber: i,
          sectionId: 'sec_quiz',
          correctOptions: ['A'],
          weightCorrect: 1.0,
        ),
    ];

    // 12 submissões: 6 fortes (acertam tudo), 6 fracas (erram tudo).
    final subs = <Submission>[
      for (var i = 0; i < 12; i++)
        Submission(
          id: 'sub_$i',
          examId: 'e1',
          studentId: 's_$i',
          answers: {
            for (var q = 1; q <= 10; q++)
              q: QuestionReadResult(
                state: BubbleReadState.marked,
                selected: [i < 6 ? 'A' : 'B'],
                confidence: 0.95,
              ),
          },
          objectiveScore: i < 6 ? 10.0 : 0.0,
          totalScore: i < 6 ? 10.0 : 0.0,
          correctCount: i < 6 ? 10 : 0,
          wrongCount: i < 6 ? 0 : 10,
          blankCount: 0,
          annulledCount: 0,
          status: SubmissionStatus.ok,
          scannedAt: DateTime(2026, 12, 28),
        ),
    ];

    final rows12 = ItemAnalysisCalculator.computeItems(
      template: spec,
      answerKey: keys,
      submissions: subs,
    );
    expect(rows12.first.discriminationIndex, 1.0);
    expect(rows12.first.diagnosisLabel, 'Ótima');

    final rows5 = ItemAnalysisCalculator.computeItems(
      template: spec,
      answerKey: keys,
      submissions: subs.take(5).toList(),
    );
    expect(rows5.first.discriminationIndex, isNull);
    expect(rows5.first.diagnosisLabel, 'N/A (mín. 10)');
  });
}
