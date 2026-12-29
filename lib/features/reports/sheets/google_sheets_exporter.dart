import 'package:intl/intl.dart';

import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import '../../../core/utils/item_analysis.dart';

class SheetsTabPreview {
  const SheetsTabPreview({
    required this.title,
    required this.headers,
    required this.rows,
    this.formulasNote,
    this.conditionalFormattingNote,
  });

  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final String? formulasNote;
  final String? conditionalFormattingNote;
}

class GoogleSheetsPayload {
  const GoogleSheetsPayload({
    required this.folderName,
    required this.spreadsheetTitle,
    required this.tabs,
    required this.scopes,
  });

  final String folderName;
  final String spreadsheetTitle;
  final List<SheetsTabPreview> tabs;
  final List<String> scopes;
}

/// Constrói o payload real das 3 abas (`Resumo da Turma`, `Matriz de Respostas`,
/// `Análise de Itens`) conforme `docs/05-integracao-google-sheets.md`.
class GoogleSheetsExporter {
  const GoogleSheetsExporter._();

  static const List<String> oauthScopes = [
    'https://www.googleapis.com/auth/drive.file',
    'https://www.googleapis.com/auth/spreadsheets',
  ];

  static GoogleSheetsPayload buildPayload({
    required Exam exam,
    required SchoolClass schoolClass,
    required TemplateSpec spec,
    required List<AnswerKeyItem> answerKey,
    required List<Submission> submissions,
  }) {
    final dateFmt = DateFormat('dd-MM-yyyy');
    final timeFmt = DateFormat('dd/MM/yyyy HH:mm');
    final subByStudent = <String, Submission>{
      for (final s in submissions)
        if (s.studentId != null) s.studentId!: s,
    };

    final students = schoolClass.activeStudents;
    final hasDisc = spec.hasDiscursiveSection;

    // Aba 1 — Resumo da Turma
    final resumoHeaders = <String>[
      'Nº',
      'Aluno',
      'Nota Final',
      '% Acerto',
      'Acertos',
      'Erros',
      'Em Branco',
      'Anuladas',
      'Objetiva',
      if (hasDisc) 'Discursiva',
      'Caderno',
      'Status',
      'Data da Correção',
    ];

    final resumoRows = <List<String>>[];
    for (var i = 0; i < students.length; i++) {
      final st = students[i];
      final sub = subByStudent[st.id];
      final rowIdx = i + 2;
      if (sub == null) {
        resumoRows.add([
          st.rollLabel,
          st.name,
          '',
          '',
          '',
          '',
          '',
          '',
          '',
          if (hasDisc) '',
          '',
          'Pendente',
          '',
        ]);
      } else {
        resumoRows.add([
          st.rollLabel,
          st.name,
          sub.totalScore.toStringAsFixed(spec.gradingDefaults.roundingDecimals),
          '=IF(E$rowIdx+F$rowIdx+G$rowIdx=0,0,E$rowIdx/(E$rowIdx+F$rowIdx+G$rowIdx))',
          sub.correctCount.toString(),
          sub.wrongCount.toString(),
          sub.blankCount.toString(),
          sub.annulledCount.toString(),
          sub.objectiveScore
              .toStringAsFixed(spec.gradingDefaults.roundingDecimals),
          if (hasDisc)
            sub.discursiveScore
                .toStringAsFixed(spec.gradingDefaults.roundingDecimals),
          sub.paperSet,
          sub.status.label,
          timeFmt.format(sub.scannedAt),
        ]);
      }
    }

    final lastRow = students.length + 1;
    resumoRows.add(List.filled(resumoHeaders.length, ''));
    resumoRows.add([
      '',
      'Média da Turma',
      '=AVERAGE(C2:C$lastRow)',
      ...List.filled(resumoHeaders.length - 3, ''),
    ]);
    resumoRows.add([
      '',
      'Mediana',
      '=MEDIAN(C2:C$lastRow)',
      ...List.filled(resumoHeaders.length - 3, ''),
    ]);
    resumoRows.add([
      '',
      'Maior / Menor',
      '=MAX(C2:C$lastRow) / =MIN(C2:C$lastRow)',
      ...List.filled(resumoHeaders.length - 3, ''),
    ]);

    // Aba 2 — Matriz de Respostas
    final sortedKeys = answerKey.where((k) => k.paperSet == 'A').toList()
      ..sort((a, b) => a.questionNumber.compareTo(b.questionNumber));

    final matrizHeaders = <String>[
      'Nº',
      'Aluno',
      'Caderno',
      for (final k in sortedKeys) 'Q${k.questionNumber.toString().padLeft(2, '0')}',
      'Nota Final',
    ];

    final matrizRows = <List<String>>[
      [
        '—',
        'GABARITO OFICIAL',
        'A',
        for (final k in sortedKeys)
          k.isAnnulled
              ? 'ANUL.'
              : (k.correctOptions.isEmpty ? '—' : k.correctOptions.join('/')),
        exam.maxScore.toStringAsFixed(spec.gradingDefaults.roundingDecimals),
      ],
      for (final st in students)
        () {
          final sub = subByStudent[st.id];
          return [
            st.rollLabel,
            st.name,
            sub?.paperSet ?? '',
            for (final k in sortedKeys)
              sub?.answers[k.questionNumber]?.displayToken ?? '',
            sub != null
                ? sub.totalScore
                    .toStringAsFixed(spec.gradingDefaults.roundingDecimals)
                : '',
          ];
        }(),
    ];

    // Aba 3 — Análise de Itens
    final items = ItemAnalysisCalculator.computeItems(
      template: spec,
      answerKey: answerKey,
      submissions: submissions,
    );

    final allOptions = <String>{
      for (final item in items) ...item.distribution.keys,
    }.toList();

    final analiseHeaders = <String>[
      'Questão',
      'Seção',
      'Gabarito',
      '% Acerto (p)',
      'Dificuldade',
      'Discriminação (D)',
      'Diagnóstico',
      for (final opt in allOptions) opt == 'Branco' ? '%Branco' : '%$opt',
    ];

    final analiseRows = items
        .map(
          (row) => [
            'Q${row.questionNumber.toString().padLeft(2, '0')}',
            row.sectionTitle,
            row.correctLabel,
            '${(row.accuracyRatio * 100).toStringAsFixed(1)}%',
            row.difficultyLabel,
            row.discriminationIndex == null
                ? 'N/A (mín. 10)'
                : row.discriminationIndex!.toStringAsFixed(2),
            row.diagnosisLabel,
            for (final opt in allOptions)
              '${((row.distribution[opt] ?? 0) * 100).toStringAsFixed(0)}%',
          ],
        )
        .toList();

    return GoogleSheetsPayload(
      folderName: 'Gabarito IA/',
      spreadsheetTitle:
          '${exam.title} — ${schoolClass.name} (${dateFmt.format(exam.examDate)})',
      scopes: oauthScopes,
      tabs: [
        SheetsTabPreview(
          title: 'Resumo da Turma',
          headers: resumoHeaders,
          rows: resumoRows,
          formulasNote:
              'Inclui =AVERAGE, =MEDIAN, =MAX, =MIN e =COUNTIF nativos.',
        ),
        SheetsTabPreview(
          title: 'Matriz de Respostas',
          headers: matrizHeaders,
          rows: matrizRows,
          conditionalFormattingNote:
              'Verde para acerto, vermelho para erro, cinza em branco e amarelo para anulada.',
        ),
        SheetsTabPreview(
          title: 'Análise de Itens',
          headers: analiseHeaders,
          rows: analiseRows,
          conditionalFormattingNote:
              'Índice de Kelley (D = top 27% − bottom 27%) com semáforo pedagógico.',
        ),
      ],
    );
  }

  /// Exporta uma aba como CSV compatível com Excel / LibreOffice (BOM UTF-8).
  static String toCsv(SheetsTabPreview tab) {
    String esc(String cell) {
      if (cell.contains(',') || cell.contains('"') || cell.contains('\n')) {
        return '"${cell.replaceAll('"', '""')}"';
      }
      return cell;
    }

    final buffer = StringBuffer()..write('\uFEFF');
    buffer.writeln(tab.headers.map(esc).join(','));
    for (final row in tab.rows) {
      buffer.writeln(row.map(esc).join(','));
    }
    return buffer.toString();
  }
}
