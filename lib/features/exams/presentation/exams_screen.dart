import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import '../../../core/state/app_store.dart';
import '../../../core/utils/item_analysis.dart';
import '../../../core/widgets/status_tag.dart';

class ExamsScreen extends ConsumerStatefulWidget {
  const ExamsScreen({super.key});

  @override
  ConsumerState<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends ConsumerState<ExamsScreen> {
  String _filter = 'all'; // all | grading | completed | ready

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStoreProvider);
    final textTheme = Theme.of(context).textTheme;

    final filtered = state.exams.where((e) {
      if (_filter == 'all') return true;
      return e.status.wireValue == _filter;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gabarito IA'),
        actions: [
          IconButton(
            tooltip: 'Configurações',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => context.go('/configuracoes'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Text(
            'Provas e correções',
            style: textTheme.headlineMedium,
          ),
          const SizedBox(height: 6),
          Text(
            'Acompanhe cada turma, imprima cartões em A4 e corrija sem precisar de internet.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _FilterPill(
                label: 'Todas (${state.exams.length})',
                selected: _filter == 'all',
                onTap: () => setState(() => _filter = 'all'),
              ),
              _FilterPill(
                label: 'Em correção',
                selected: _filter == 'grading',
                onTap: () => setState(() => _filter = 'grading'),
              ),
              _FilterPill(
                label: 'Prontas',
                selected: _filter == 'ready',
                onTap: () => setState(() => _filter = 'ready'),
              ),
              _FilterPill(
                label: 'Concluídas',
                selected: _filter == 'completed',
                onTap: () => setState(() => _filter = 'completed'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (filtered.isEmpty)
            _EmptyExamsState(
              onCreateExam: () => _openCreateExamDialog(context),
              onExploreTemplates: () => context.go('/modelos'),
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
                  for (var i = 0; i < filtered.length; i++) ...[
                    _ExamLedgerRow(exam: filtered[i]),
                    if (i < filtered.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_exams',
        backgroundColor: AppColors.azulBic,
        foregroundColor: Colors.white,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        onPressed: () => _openCreateExamDialog(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nova prova'),
      ),
    );
  }

  Future<void> _openCreateExamDialog(BuildContext context) async {
    final state = ref.read(appStoreProvider);
    if (state.classes.isEmpty || state.templates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cadastre ao menos uma turma e um modelo antes de criar a prova.'),
        ),
      );
      return;
    }

    final titleCtrl = TextEditingController();
    final subjectCtrl = TextEditingController(text: state.profile.defaultSubject);
    var selectedClassId = state.classes.first.id;
    var selectedTemplate = state.templates.first;
    var examDate = DateTime.now();

    final created = await showModalBottomSheet<Exam>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.folha,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.viewInsetsOf(ctx).bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Criar nova prova',
                            style: Theme.of(ctx).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Título da prova',
                        hintText: 'Ex.: Avaliação mensal de álgebra',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: subjectCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Disciplina',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedClassId,
                      decoration: const InputDecoration(labelText: 'Turma'),
                      items: [
                        for (final c in state.classes)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text('${c.name} (${c.activeStudents.length} alunos)'),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => selectedClassId = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedTemplate.templateId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Modelo de folha de gabarito',
                      ),
                      items: [
                        for (final t in state.templates)
                          DropdownMenuItem(
                            value: t.templateId,
                            child: Text(
                              '${t.name} (${t.totalQuestionCount}q, ${t.cardsPerPageLabel})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        final found = state.templateById(v ?? '');
                        if (found != null) {
                          setModalState(() => selectedTemplate = found);
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Uma cópia fixa do modelo é salva nesta prova para que edições futuras não alterem cartões já impressos.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: () async {
                        final title = titleCtrl.text.trim();
                        if (title.isEmpty) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text('Informe o título da prova para continuar.'),
                            ),
                          );
                          return;
                        }
                        final exam = await ref
                            .read(appStoreProvider.notifier)
                            .createExam(
                              title: title,
                              classId: selectedClassId,
                              template: selectedTemplate,
                              subject: subjectCtrl.text,
                              examDate: examDate,
                            );
                        if (ctx.mounted) Navigator.pop(ctx, exam);
                      },
                      child: const Text('Criar prova'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (created != null && context.mounted) {
      context.push('/provas/${created.id}');
    }
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.azulBicFundo : AppColors.folha,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.azulBic : AppColors.borda,
          ),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: selected ? AppColors.azulBic : AppColors.tinta,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
        ),
      ),
    );
  }
}

class _ExamLedgerRow extends ConsumerWidget {
  const _ExamLedgerRow({required this.exam});

  final Exam exam;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStoreProvider);
    final cls = state.classById(exam.classId);
    final subs = state.submissionsForExam(exam.id);
    final totalStudents = cls?.activeStudents.length ?? 0;
    final gradedCount = subs.length;
    final progress = totalStudents == 0
        ? 0.0
        : (gradedCount / totalStudents).clamp(0.0, 1.0);
    final conflictCount =
        subs.where((s) => s.status == SubmissionStatus.conflict).length;
    final spec = TemplateSpec.fromJsonString(exam.templateSnapshotJson);
    final summary = ItemAnalysisCalculator.computeSummary(
      submissions: subs,
      maxScore: exam.maxScore,
    );
    final dateStr = DateFormat('dd/MM/yyyy').format(exam.examDate);
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: () => context.push('/provas/${exam.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(exam.title, style: textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        '${cls?.name ?? 'Turma'} em $dateStr',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (conflictCount > 0)
                  StatusTag.warning('$conflictCount conflito', compact: true)
                else if (exam.status == ExamStatus.completed)
                  StatusTag.ok('Concluída', compact: true)
                else if (gradedCount > 0)
                  StatusTag.info('Em correção', compact: true)
                else
                  StatusTag.neutral('Pronta', compact: true),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: AppColors.prancheta,
                valueColor: AlwaysStoppedAnimation<Color>(
                  exam.status == ExamStatus.completed
                      ? AppColors.verdeAcerto
                      : AppColors.azulBic,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Flexible(
                  child: Text(
                    '$gradedCount/$totalStudents corrigidas',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.tabular(
                      textTheme.bodySmall!.copyWith(
                        color: AppColors.tinta,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: gradedCount > 0
                        ? Text(
                            'Média ${summary.average.toStringAsFixed(1).replaceAll('.', ',')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.tabular(
                              textTheme.bodySmall!.copyWith(
                                color: AppColors.tinta,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )
                        : Text(
                            '${spec.totalQuestionCount}q, ${spec.cardsPerPageLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall,
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () =>
                        context.push('/provas/${exam.id}/scanner'),
                    icon: const Icon(Icons.document_scanner_outlined, size: 18),
                    label: Text(gradedCount == 0 ? 'Escanear' : 'Continuar'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      backgroundColor: AppColors.azulBicFundo,
                    ),
                    onPressed: () => context.push(
                      gradedCount > 0
                          ? '/provas/${exam.id}/relatorio'
                          : '/provas/${exam.id}/gabarito',
                    ),
                    icon: Icon(
                      gradedCount > 0
                          ? Icons.bar_chart_rounded
                          : Icons.fact_check_outlined,
                      size: 18,
                    ),
                    label: Text(gradedCount > 0 ? 'Relatórios' : 'Gabarito'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyExamsState extends StatelessWidget {
  const _EmptyExamsState({
    required this.onCreateExam,
    required this.onExploreTemplates,
  });

  final VoidCallback onCreateExam;
  final VoidCallback onExploreTemplates;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.folha,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.assignment_outlined,
            size: 32,
            color: AppColors.azulBic,
          ),
          const SizedBox(height: 12),
          Text(
            'Nenhuma prova neste filtro',
            style: textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            'Crie uma nova prova escolhendo uma turma e um modelo de folha para gerar o PDF e começar a corrigir.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: onCreateExam,
                child: const Text('Criar prova'),
              ),
              OutlinedButton(
                onPressed: onExploreTemplates,
                child: const Text('Ver modelos'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
