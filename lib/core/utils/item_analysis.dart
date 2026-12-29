import 'dart:math' as math;

import '../models/classroom_models.dart';
import '../models/template_spec.dart';

class ItemAnalysisRow {
  const ItemAnalysisRow({
    required this.questionNumber,
    required this.sectionTitle,
    required this.correctLabel,
    required this.isAnnulled,
    required this.accuracyRatio,
    required this.difficultyLabel,
    required this.discriminationIndex,
    required this.diagnosisLabel,
    required this.distribution,
  });

  final int questionNumber;
  final String sectionTitle;
  final String correctLabel;
  final bool isAnnulled;
  final double accuracyRatio;
  final String difficultyLabel;

  /// Índice de Kelley `D = p_top27 - p_bottom27`. `null` quando N < 10.
  final double? discriminationIndex;
  final String diagnosisLabel;

  /// Percentuais [0..1] por opção (`A`, `B`, ..., `Branco`, `Multi`).
  final Map<String, double> distribution;
}

class ExamSummaryStats {
  const ExamSummaryStats({
    required this.count,
    required this.average,
    required this.median,
    required this.maxScore,
    required this.minScore,
    required this.histogram,
  });

  final int count;
  final double average;
  final double median;
  final double maxScore;
  final double minScore;

  /// 5 faixas de distribuição proporcional ao maxScore:
  /// `[0-20%, 20-40%, 40-60%, 60-80%, 80-100%]`.
  final List<int> histogram;
}

/// Cálculo estatístico da turma e Análise de Itens (Kelley 27%).
class ItemAnalysisCalculator {
  const ItemAnalysisCalculator._();

  static ExamSummaryStats computeSummary({
    required List<Submission> submissions,
    required double maxScore,
  }) {
    if (submissions.isEmpty) {
      return const ExamSummaryStats(
        count: 0,
        average: 0,
        median: 0,
        maxScore: 0,
        minScore: 0,
        histogram: [0, 0, 0, 0, 0],
      );
    }

    final scores = submissions.map((s) => s.totalScore).toList()..sort();
    final sum = scores.fold<double>(0, (acc, v) => acc + v);
    final avg = sum / scores.length;
    final mid = scores.length ~/ 2;
    final median = scores.length.isOdd
        ? scores[mid]
        : (scores[mid - 1] + scores[mid]) / 2.0;

    final bins = List<int>.filled(5, 0);
    final safeMax = maxScore <= 0 ? 10.0 : maxScore;
    for (final score in scores) {
      final ratio = (score / safeMax).clamp(0.0, 1.0);
      final idx = ratio >= 1.0 ? 4 : (ratio * 5).floor();
      bins[idx]++;
    }

    return ExamSummaryStats(
      count: scores.length,
      average: avg,
      median: median,
      maxScore: scores.last,
      minScore: scores.first,
      histogram: bins,
    );
  }

  static List<ItemAnalysisRow> computeItems({
    required TemplateSpec template,
    required List<AnswerKeyItem> answerKey,
    required List<Submission> submissions,
    String paperSet = 'A',
  }) {
    final keyMap = <int, AnswerKeyItem>{
      for (final k in answerKey.where((e) => e.paperSet == paperSet))
        k.questionNumber: k,
    };

    final n = submissions.length;
    final sortedSubs = [...submissions]
      ..sort((a, b) => b.totalScore.compareTo(a.totalScore));
    final groupSize = n >= 10 ? math.max(1, (n * 0.27).round()) : 0;
    final topGroup =
        groupSize > 0 ? sortedSubs.take(groupSize).toList() : <Submission>[];
    final bottomGroup = groupSize > 0
        ? sortedSubs.skip(n - groupSize).toList()
        : <Submission>[];

    final rows = <ItemAnalysisRow>[];

    for (final section in template.sections) {
      if (!section.isObjective) continue;
      final start = section.startQuestionNumber ?? 1;
      final count = section.questionCount ?? 0;
      final options = section.options ?? const ['A', 'B', 'C', 'D', 'E'];

      for (var i = 0; i < count; i++) {
        final qNum = start + i;
        final key = keyMap[qNum];
        final isAnnulled = key?.isAnnulled ?? false;
        final correctOpts = key?.correctOptions ?? const <String>[];

        final counts = <String, int>{
          for (final opt in options) opt: 0,
          'Branco': 0,
          'Multi': 0,
        };

        var correctHits = 0;
        for (final sub in submissions) {
          final read = sub.answers[qNum];
          if (read == null ||
              read.state == BubbleReadState.blank ||
              read.selected.isEmpty) {
            counts['Branco'] = (counts['Branco'] ?? 0) + 1;
          } else if (read.state == BubbleReadState.multiple) {
            counts['Multi'] = (counts['Multi'] ?? 0) + 1;
          } else {
            final choice = read.selected.first;
            counts[choice] = (counts[choice] ?? 0) + 1;
            if (correctOpts.contains(choice)) {
              correctHits++;
            }
          }
        }

        final accuracy = n == 0 ? 0.0 : correctHits / n;
        final difficulty = isAnnulled
            ? 'Anulada'
            : (accuracy >= 0.70
                ? 'Fácil'
                : (accuracy >= 0.30 ? 'Média' : 'Difícil'));

        double? discrimination;
        String diagnosis;
        if (isAnnulled) {
          discrimination = null;
          diagnosis = 'Anulada';
        } else if (n < 10) {
          discrimination = null;
          diagnosis = 'N/A (mín. 10)';
        } else {
          final pTop = topGroup
                  .where((s) {
                    final r = s.answers[qNum];
                    return r != null &&
                        r.state != BubbleReadState.multiple &&
                        r.selected.isNotEmpty &&
                        correctOpts.contains(r.selected.first);
                  })
                  .length /
              topGroup.length;
          final pBottom = bottomGroup
                  .where((s) {
                    final r = s.answers[qNum];
                    return r != null &&
                        r.state != BubbleReadState.multiple &&
                        r.selected.isNotEmpty &&
                        correctOpts.contains(r.selected.first);
                  })
                  .length /
              bottomGroup.length;
          discrimination = double.parse((pTop - pBottom).toStringAsFixed(2));
          if (discrimination >= 0.30) {
            diagnosis = 'Ótima';
          } else if (discrimination >= 0.15) {
            diagnosis = 'Aceitável';
          } else {
            diagnosis = 'Revisar';
          }
        }

        final distribution = counts.map(
          (k, v) => MapEntry(k, n == 0 ? 0.0 : v / n),
        );

        rows.add(
          ItemAnalysisRow(
            questionNumber: qNum,
            sectionTitle: section.title,
            correctLabel: isAnnulled
                ? 'ANULADA'
                : (correctOpts.isEmpty ? '—' : correctOpts.join('/')),
            isAnnulled: isAnnulled,
            accuracyRatio: accuracy,
            difficultyLabel: difficulty,
            discriminationIndex: discrimination,
            diagnosisLabel: diagnosis,
            distribution: distribution,
          ),
        );
      }
    }

    return rows;
  }
}
