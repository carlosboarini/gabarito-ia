import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import '../../../core/state/app_store.dart';
import '../../../core/utils/item_analysis.dart';
import '../../../core/widgets/status_tag.dart';
import '../../reports/presentation/sheets_sync_sheet.dart';
import '../../scanner/engine/qr_payload_codec.dart';
import '../../templates/pdf/pdf_sheet_generator.dart';
import '../../templates/presentation/widgets/compact_print_dialog.dart';

class ExamDetailScreen extends ConsumerWidget {
  const ExamDetailScreen({super.key, required this.examId});

  final String examId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStoreProvider);
    final exam = state.examById(examId);

    if (exam == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Prova')),
        body: const Center(child: Text('Prova não encontrada.')),
      );
    }

    final cls = state.classById(exam.classId);
    final spec = TemplateSpec.fromJsonString(exam.templateSnapshotJson);
    final keys = state.keysForExam(exam.id, paperSet: exam.paperSets.first);
    final subs = state.submissionsForExam(exam.id);
    final exportState = state.sheetExports[exam.id];
    final students = cls?.activeStudents ?? const [];
    final subByStudent = {
      for (final s in subs)
        if (s.studentId != null) s.studentId!: s,
    };
    final summary = ItemAnalysisCalculator.computeSummary(
      submissions: subs,
      maxScore: exam.maxScore,
    );
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(exam.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'delete') {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Excluir prova?'),
                    content: const Text(
                      'As leituras e o gabarito locais serão removidos. Planilhas já criadas no Google Drive continuam intactas.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancelar'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.vermelhoErro,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Excluir'),
                      ),
                    ],
                  ),
                );
                if (confirm == true && context.mounted) {
                  await ref.read(appStoreProvider.notifier).deleteExam(exam.id);
                  if (context.mounted) context.go('/provas');
                }
              }
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(
                value: 'delete',
                child: Text('Excluir prova'),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Text(
            '${cls?.name ?? 'Turma'} aplicada em ${DateFormat('dd/MM/yyyy').format(exam.examDate)}',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 2),
          Text(
            '${spec.totalQuestionCount} questões, ${spec.cardsPerPageLabel}, ${spec.studentId.mode.label}',
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: 16),

          // Faixa horizontal de 3 métricas tabulares separadas por pautas verticais.
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.folha,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borda),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _MetricCell(
                    label: 'Corrigidas',
                    value: '${subs.length}/${students.length}',
                  ),
                ),
                Container(width: 1, height: 34, color: AppColors.borda),
                Expanded(
                  child: _MetricCell(
                    label: 'Média',
                    value: subs.isEmpty
                        ? '—'
                        : summary.average.toStringAsFixed(1).replaceAll('.', ','),
                  ),
                ),
                Container(width: 1, height: 34, color: AppColors.borda),
                Expanded(
                  child: _MetricCell(
                    label: 'Google Sheets',
                    value: exportState == null
                        ? 'Não enviada'
                        : exportState.lastSyncStatus.label,
                    accent: exportState?.lastSyncStatus == SheetSyncStatus.synced
                        ? AppColors.verdeAcerto
                        : (exportState?.lastSyncStatus ==
                                SheetSyncStatus.pending
                            ? AppColors.ambarAtencao
                            : AppColors.grafite),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          // Ação principal da prova.
          FilledButton.icon(
            onPressed: () => context.push('/provas/${exam.id}/scanner'),
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(
              subs.isEmpty
                  ? 'Escanear cartões'
                  : 'Escanear cartões (${subs.length}/${students.length})',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openPdfPreview(
                    context,
                    exam: exam,
                    spec: spec,
                    schoolName: state.profile.schoolName,
                    className: cls?.name,
                    students: students,
                  ),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 19),
                  label: const Text('Baixar PDF'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/provas/${exam.id}/gabarito'),
                  icon: const Icon(Icons.fact_check_outlined, size: 19),
                  label: Text('Gabarito (${keys.length})'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/provas/${exam.id}/relatorio'),
                  icon: const Icon(Icons.bar_chart_rounded, size: 19),
                  label: const Text('Relatórios'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => showSheetsSyncSheet(context, exam.id),
                  icon: const Icon(Icons.table_chart_outlined, size: 19),
                  label: const Text('Google Sheets'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              final qrRaw = QrPayloadCodec.encode(
                examId8: exam.examCode8,
                tplHash6: exam.tplHash6,
                paperSet: exam.paperSets.first,
                studentRef: '',
              );
              final safeBase = exam.title
                  .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
              openCompactPrintPreview(
                context,
                spec: spec,
                schoolName: state.profile.schoolName,
                examTitle: exam.title,
                className: cls?.name ?? '',
                subject: exam.subject,
                qrPayloadRaw: qrRaw,
                exportFileBaseName: 'Recorte_$safeBase',
              );
            },
            icon: const Icon(Icons.crop_free_rounded, size: 19),
            label: const Text('Recorte p/ print e colar na prova'),
          ),

          const SizedBox(height: 24),
          Row(
            children: [
              Text('Alunos da turma', style: textTheme.titleLarge),
              const Spacer(),
              Text(
                '${students.length} registros',
                style: AppTheme.tabular(textTheme.bodySmall!),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: AppColors.folha,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borda),
            ),
            child: Column(
              children: [
                for (var i = 0; i < students.length; i++) ...[
                  _StudentSubmissionTile(
                    student: students[i],
                    submission: subByStudent[students[i].id],
                    maxScore: exam.maxScore,
                    onTap: () {
                      final sub = subByStudent[students[i].id];
                      if (sub != null) {
                        context.push(
                          '/provas/${exam.id}/revisao/${sub.id}',
                        );
                      } else {
                        context.push('/provas/${exam.id}/scanner');
                      }
                    },
                  ),
                  if (i < students.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openPdfPreview(
    BuildContext context, {
    required Exam exam,
    required TemplateSpec spec,
    required String schoolName,
    String? className,
    required List<Student> students,
  }) async {
    var chosenSet = exam.paperSets.first;
    if (exam.paperSets.length > 1) {
      final selected = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: AppColors.folha,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
        ),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'Escolher caderno para PDF',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'O QR Code de cada cartão incluirá o caderno escolhido.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < exam.paperSets.length; i++) ...[
                  ListTile(
                    leading: const Icon(
                      Icons.description_outlined,
                      color: AppColors.azulBic,
                    ),
                    title: Text('Caderno ${exam.paperSets[i]}'),
                    onTap: () => Navigator.pop(ctx, exam.paperSets[i]),
                  ),
                  if (i < exam.paperSets.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        ),
      );
      if (selected == null || !context.mounted) return;
      chosenSet = selected;
    }

    try {
      final bytes = await PdfSheetGenerator.generate(
        spec: spec,
        examCode8: exam.examCode8,
        tplHash6: exam.tplHash6,
        examTitle: exam.title,
        schoolName: schoolName,
        subject: exam.subject,
        className: className,
        examDate: exam.examDate,
        paperSet: chosenSet,
        preprintedStudents: students,
      );
      if (!context.mounted) return;
      final fileName = exam.paperSets.length > 1
          ? '${exam.title}_Caderno_$chosenSet.pdf'
          : '${exam.title}.pdf';
      await Printing.layoutPdf(
        name: fileName,
        onLayout: (_) async => bytes,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível gerar o PDF: $e')),
      );
    }
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.label,
    required this.value,
    this.accent,
  });

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.tabular(
            textTheme.titleMedium!.copyWith(
              color: accent ?? AppColors.tinta,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: textTheme.bodySmall),
      ],
    );
  }
}

class _StudentSubmissionTile extends StatelessWidget {
  const _StudentSubmissionTile({
    required this.student,
    required this.submission,
    required this.maxScore,
    required this.onTap,
  });

  final Student student;
  final Submission? submission;
  final double maxScore;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  student.rollLabel,
                  style: AppTheme.tabular(
                    textTheme.bodyMedium!.copyWith(color: AppColors.grafite),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  student.name,
                  style: textTheme.bodyLarge,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              if (submission == null)
                StatusTag.neutral('Pendente', compact: true)
              else ...[
                if (submission!.status == SubmissionStatus.conflict)
                  StatusTag.warning('Conflito', compact: true)
                else
                  Text(
                    '${submission!.totalScore.toStringAsFixed(1).replaceAll('.', ',')} / ${maxScore.toStringAsFixed(0)}',
                    style: AppTheme.tabular(
                      textTheme.titleMedium!.copyWith(color: AppColors.tinta),
                    ),
                  ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.grafite,
                  size: 20,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
