import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/models/template_spec.dart';
import '../../../core/state/app_store.dart';
import '../../../core/utils/item_analysis.dart';
import '../../../core/widgets/status_tag.dart';
import '../export/file_export_helper.dart';
import '../export/student_report_pdf_generator.dart';
import '../export/xlsx_workbook_generator.dart';
import '../sheets/google_sheets_exporter.dart';
import 'sheets_sync_sheet.dart';

class ExamReportScreen extends ConsumerStatefulWidget {
  const ExamReportScreen({super.key, required this.examId});

  final String examId;

  @override
  ConsumerState<ExamReportScreen> createState() => _ExamReportScreenState();
}

class _ExamReportScreenState extends ConsumerState<ExamReportScreen> {
  String? _selectedPaperSet;
  bool _exportingPack = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStoreProvider);
    final exam = state.examById(widget.examId);

    if (exam == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Relatórios')),
        body: const Center(child: Text('Prova não encontrada.')),
      );
    }

    final activePaperSet = (_selectedPaperSet != null &&
            exam.paperSets.contains(_selectedPaperSet))
        ? _selectedPaperSet!
        : exam.paperSets.first;

    final cls = state.classById(exam.classId);
    final spec = TemplateSpec.fromJsonString(exam.templateSnapshotJson);
    final keys = state.keysForExam(exam.id);
    final subs = state.submissionsForExam(exam.id);
    final summary = ItemAnalysisCalculator.computeSummary(
      submissions: subs,
      maxScore: exam.maxScore,
    );
    final filteredSubsForItems = exam.paperSets.length > 1
        ? subs.where((s) => s.paperSet == activePaperSet).toList()
        : subs;
    final items = ItemAnalysisCalculator.computeItems(
      template: spec,
      answerKey: keys,
      submissions: filteredSubsForItems,
      paperSet: activePaperSet,
    );
    final textTheme = Theme.of(context).textTheme;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Relatórios'),
          actions: [
            IconButton(
              tooltip: 'Google Sheets',
              icon: const Icon(Icons.table_chart_outlined),
              onPressed: () => showSheetsSyncSheet(context, exam.id),
            ),
          ],
          bottom: const TabBar(
            labelColor: AppColors.azulBic,
            unselectedLabelColor: AppColors.grafite,
            indicatorColor: AppColors.azulBic,
            tabs: [
              Tab(text: 'Resumo'),
              Tab(text: 'Itens'),
              Tab(text: 'Alunos'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Aba 1: Resumo da Turma
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(exam.title, style: textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  '${cls?.name ?? 'Turma'} com ${summary.count} provas corrigidas',
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.folha,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.borda),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _StatPair(
                              label: 'Média',
                              value: summary.average
                                  .toStringAsFixed(1)
                                  .replaceAll('.', ','),
                            ),
                          ),
                          Expanded(
                            child: _StatPair(
                              label: 'Mediana',
                              value: summary.median
                                  .toStringAsFixed(1)
                                  .replaceAll('.', ','),
                            ),
                          ),
                          Expanded(
                            child: _StatPair(
                              label: 'Maior',
                              value: summary.maxScore
                                  .toStringAsFixed(1)
                                  .replaceAll('.', ','),
                            ),
                          ),
                          Expanded(
                            child: _StatPair(
                              label: 'Menor',
                              value: summary.minScore
                                  .toStringAsFixed(1)
                                  .replaceAll('.', ','),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text('Distribuição de notas', style: textTheme.titleLarge),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.folha,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.borda),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < 5; i++) ...[
                        _HistogramBarRow(
                          label: '${i * 20}–${(i + 1) * 20}%',
                          count: summary.histogram[i],
                          maxCount: summary.histogram.fold<int>(1, math.max),
                        ),
                        if (i < 4) const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => showSheetsSyncSheet(context, exam.id),
                  icon: const Icon(Icons.table_chart_outlined),
                  label: const Text('Enviar para o Google Sheets'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: cls == null
                      ? null
                      : () async {
                          final payload = GoogleSheetsExporter.buildPayload(
                            exam: exam,
                            schoolClass: cls,
                            spec: spec,
                            answerKey: keys,
                            submissions: subs,
                          );
                          final bytes = XlsxWorkbookGenerator.generate(payload);
                          final safeTitle = payload.spreadsheetTitle
                              .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
                          final saved = await exportBinaryFile(
                            filename: '$safeTitle.xlsx',
                            bytes: bytes,
                            mimeType:
                                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Planilha Excel exportada: $saved'),
                            ),
                          );
                        },
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('Exportar Excel (.xlsx) offline'),
                ),
              ],
            ),

            // Aba 2: Análise de Itens (Kelley 27%)
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Diagnóstico por questão',
                  style: textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'Índice de discriminação D de Kelley (27% maiores menos 27% menores). Valores abaixo de 0,15 pedem revisão.',
                  style: textTheme.bodySmall,
                ),
                if (exam.paperSets.length > 1) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final set in exam.paperSets)
                        ChoiceChip(
                          showCheckmark: false,
                          label: Text('Caderno $set'),
                          selected: activePaperSet == set,
                          onSelected: (_) =>
                              setState(() => _selectedPaperSet = set),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                if (filteredSubsForItems.isEmpty)
                  Text(
                    exam.paperSets.length > 1
                        ? 'Nenhuma prova corrigida do Caderno $activePaperSet.'
                        : 'Escaneie provas para gerar a análise de itens.',
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.folha,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.borda),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          _ItemAnalysisTile(row: items[i]),
                          if (i < items.length - 1) const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
              ],
            ),

            // Aba 3: Boletins por aluno
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (subs.isEmpty)
                  const Text('Nenhuma prova corrigida ainda.')
                else ...[
                  OutlinedButton.icon(
                    onPressed: _exportingPack
                        ? null
                        : () async {
                            setState(() => _exportingPack = true);
                            try {
                              final store = ref.read(scanImageStoreProvider);
                              final photos = <String, Uint8List>{};
                              for (final sub in subs) {
                                final p = sub.warpedImagePath;
                                if (p != null && p.isNotEmpty) {
                                  final bytes =
                                      await store.readRectifiedJpeg(p);
                                  if (bytes != null && bytes.isNotEmpty) {
                                    photos[sub.id] = bytes;
                                  }
                                }
                              }
                              final packBytes = await StudentReportPdfGenerator
                                  .generateClassPack(
                                exam: exam,
                                spec: spec,
                                schoolName: state.profile.schoolName,
                                className: cls?.name ?? '',
                                students: cls?.students ?? const [],
                                submissions: subs,
                                answerKey: keys,
                                rectifiedBySubmissionId: photos,
                              );
                              if (!context.mounted) return;
                              await Printing.layoutPdf(
                                name: 'Boletins_${exam.title}.pdf',
                                onLayout: (_) async => packBytes,
                              );
                            } finally {
                              if (mounted) {
                                setState(() => _exportingPack = false);
                              }
                            }
                          },
                    icon: _exportingPack
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: Text(
                      _exportingPack
                          ? 'Gerando boletins...'
                          : 'Baixar todos os boletins (PDF único)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Material(
                    color: AppColors.folha,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: AppColors.borda),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < subs.length; i++) ...[
                          () {
                            final sub = subs[i];
                            final student = cls?.students
                                .where((s) => s.id == sub.studentId)
                                .firstOrNull;
                            return ListTile(
                              onTap: () => context.push(
                                '/provas/${exam.id}/revisao/${sub.id}',
                              ),
                              leading: Text(
                                student?.rollLabel ?? '—',
                                style: AppTheme.tabular(textTheme.titleMedium!),
                              ),
                              title: Text(student?.name ?? 'Aluno não vinculado'),
                              subtitle: Text(
                                '${sub.correctCount} ${sub.correctCount == 1 ? 'acerto' : 'acertos'}, '
                                '${sub.wrongCount} ${sub.wrongCount == 1 ? 'erro' : 'erros'}, '
                                '${sub.blankCount} em branco',
                                style: textTheme.bodySmall,
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    sub.totalScore
                                        .toStringAsFixed(1)
                                        .replaceAll('.', ','),
                                    style: AppTheme.tabular(
                                      textTheme.titleMedium!.copyWith(
                                        color: AppColors.azulBic,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (student != null)
                                    IconButton(
                                      tooltip: 'Baixar boletim PDF',
                                      icon: const Icon(
                                        Icons.picture_as_pdf_outlined,
                                        size: 20,
                                        color: AppColors.grafite,
                                      ),
                                      onPressed: () async {
                                        final scanPath = sub.warpedImagePath;
                                        final scanBytes = scanPath != null
                                            ? await ref
                                                .read(scanImageStoreProvider)
                                                .readRectifiedJpeg(scanPath)
                                            : null;
                                        final bytes =
                                            await StudentReportPdfGenerator.generate(
                                          exam: exam,
                                          spec: spec,
                                          schoolName: state.profile.schoolName,
                                          className: cls?.name ?? '',
                                          student: student,
                                          submission: sub,
                                          answerKey: keys,
                                          rectifiedImageJpeg: scanBytes,
                                        );
                                        if (!context.mounted) return;
                                        await Printing.layoutPdf(
                                          name:
                                              'Boletim_${student.rollLabel}_${exam.title}.pdf',
                                          onLayout: (_) async => bytes,
                                        );
                                      },
                                    ),
                                ],
                              ),
                            );
                          }(),
                          if (i < subs.length - 1) const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPair extends StatelessWidget {
  const _StatPair({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(
          value,
          style: AppTheme.tabular(textTheme.headlineSmall!),
        ),
        const SizedBox(height: 2),
        Text(label, style: textTheme.bodySmall),
      ],
    );
  }
}

class _HistogramBarRow extends StatelessWidget {
  const _HistogramBarRow({
    required this.label,
    required this.count,
    required this.maxCount,
  });

  final String label;
  final int count;
  final int maxCount;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ratio = maxCount == 0 ? 0.0 : count / maxCount;
    return Row(
      children: [
        SizedBox(
          width: 68,
          child: Text(label, style: AppTheme.tabular(textTheme.bodySmall!)),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 14,
              backgroundColor: AppColors.prancheta,
              valueColor: const AlwaysStoppedAnimation(AppColors.azulBic),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 24,
          child: Text(
            '$count',
            textAlign: TextAlign.end,
            style: AppTheme.tabular(
              textTheme.labelMedium!.copyWith(
                color: AppColors.tinta,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ItemAnalysisTile extends StatelessWidget {
  const _ItemAnalysisTile({required this.row});
  final ItemAnalysisRow row;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final pct = (row.accuracyRatio * 100).round();

    Widget badge;
    if (row.isAnnulled) {
      badge = StatusTag.warning('Anulada', compact: true);
    } else if (row.diagnosisLabel == 'Ótima') {
      badge = StatusTag.ok('D ${row.discriminationIndex!.toStringAsFixed(2)}', compact: true);
    } else if (row.diagnosisLabel == 'Revisar') {
      badge = StatusTag.error('Revisar', compact: true);
    } else if (row.diagnosisLabel == 'Aceitável') {
      badge = StatusTag.warning('D ${row.discriminationIndex!.toStringAsFixed(2)}', compact: true);
    } else {
      badge = StatusTag.neutral(row.diagnosisLabel, compact: true);
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Q${row.questionNumber.toString().padLeft(2, '0')}',
                style: AppTheme.tabular(textTheme.titleMedium!),
              ),
              const SizedBox(width: 8),
              Text(
                'Gabarito ${row.correctLabel}',
                style: textTheme.bodySmall,
              ),
              const Spacer(),
              badge,
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: row.isAnnulled ? 1.0 : row.accuracyRatio,
                    minHeight: 6,
                    backgroundColor: AppColors.prancheta,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      row.isAnnulled
                          ? AppColors.ambarAtencao
                          : (row.accuracyRatio >= 0.7
                              ? AppColors.verdeAcerto
                              : (row.accuracyRatio >= 0.3
                                  ? AppColors.azulBic
                                  : AppColors.vermelhoErro)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                row.isAnnulled ? '100%' : '$pct%',
                style: AppTheme.tabular(
                  textTheme.labelMedium!.copyWith(
                    color: AppColors.tinta,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            row.distribution.entries
                .where((e) => e.value > 0)
                .map((e) => '${e.key} ${(e.value * 100).round()}%')
                .join('   '),
            style: AppTheme.tabular(textTheme.bodySmall!),
          ),
        ],
      ),
    );
  }
}
