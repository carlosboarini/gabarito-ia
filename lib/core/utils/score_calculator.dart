import 'dart:math' as math;

import '../models/classroom_models.dart';
import '../models/template_spec.dart';

class ScoreBreakdown {
  const ScoreBreakdown({
    required this.objectiveScore,
    required this.discursiveScore,
    required this.totalScore,
    required this.correctCount,
    required this.wrongCount,
    required this.blankCount,
    required this.annulledCount,
  });

  final double objectiveScore;
  final double discursiveScore;
  final double totalScore;
  final int correctCount;
  final int wrongCount;
  final int blankCount;
  final int annulledCount;
}

/// Motor determinístico de correção e recálculo retroativo.
class ScoreCalculator {
  const ScoreCalculator._();

  static ScoreBreakdown calculate({
    required Map<int, QuestionReadResult> answers,
    required List<AnswerKeyItem> answerKey,
    required double discursiveScore,
    required GradingDefaults gradingDefaults,
    String paperSet = 'A',
  }) {
    final keyItems =
        answerKey.where((k) => k.paperSet == paperSet).toList()
          ..sort((a, b) => a.questionNumber.compareTo(b.questionNumber));

    var objective = 0.0;
    var correct = 0;
    var wrong = 0;
    var blank = 0;
    var annulled = 0;

    for (final key in keyItems) {
      if (key.isAnnulled) {
        annulled++;
        objective += key.weightCorrect;
        continue;
      }

      final read = answers[key.questionNumber];
      if (read == null ||
          read.state == BubbleReadState.blank ||
          read.selected.isEmpty) {
        blank++;
        objective += key.weightBlank;
        continue;
      }

      if (read.state == BubbleReadState.multiple) {
        wrong++;
        objective += key.weightWrong;
        continue;
      }

      // MARKED ou AMBIGUOUS com seleção principal.
      final chosen = read.selected.first;
      if (key.correctOptions.contains(chosen)) {
        correct++;
        objective += key.weightCorrect;
      } else {
        wrong++;
        objective += key.weightWrong;
      }
    }

    var total = objective + discursiveScore;
    if (!gradingDefaults.allowNegativeFinalScore) {
      total = math.max(0.0, total);
    }

    return ScoreBreakdown(
      objectiveScore: _round(objective, gradingDefaults.roundingDecimals),
      discursiveScore: _round(discursiveScore, gradingDefaults.roundingDecimals),
      totalScore: _round(total, gradingDefaults.roundingDecimals),
      correctCount: correct,
      wrongCount: wrong,
      blankCount: blank,
      annulledCount: annulled,
    );
  }

  /// Recalcula uma submissão mantendo metadados de aluno e status manual.
  static Submission recalculateSubmission({
    required Submission submission,
    required List<AnswerKeyItem> answerKey,
    required GradingDefaults gradingDefaults,
  }) {
    final breakdown = calculate(
      answers: submission.answers,
      answerKey: answerKey,
      discursiveScore: submission.discursiveScore,
      gradingDefaults: gradingDefaults,
      paperSet: submission.paperSet,
    );
    return submission.copyWith(
      objectiveScore: breakdown.objectiveScore,
      discursiveScore: breakdown.discursiveScore,
      totalScore: breakdown.totalScore,
      correctCount: breakdown.correctCount,
      wrongCount: breakdown.wrongCount,
      blankCount: breakdown.blankCount,
      annulledCount: breakdown.annulledCount,
    );
  }

  static double _round(double value, int decimals) {
    final factor = math.pow(10, decimals);
    return (value * factor).round() / factor;
  }
}
