import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/models/template_spec.dart';
import '../../../core/state/app_store.dart';
import '../../../core/widgets/status_tag.dart';
import '../domain/layout_calculator.dart';
import 'widgets/sheet_live_preview.dart';

class TemplatesScreen extends ConsumerWidget {
  const TemplatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStoreProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Modelos de folha'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Text(
            'Monte o gabarito do seu jeito',
            style: textTheme.headlineMedium,
          ),
          const SizedBox(height: 6),
          Text(
            'Escolha um ponto de partida ou crie um recorte compacto para colar na prova, ou 1, 2 e 4 cartões por A4.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 18),
          for (final tpl in state.templates) ...[
            _TemplateGalleryItem(
              spec: tpl,
              schoolName: state.profile.schoolName,
              onEdit: () => context.push('/modelos/editor', extra: tpl),
              onDuplicate: () {
                final copy = tpl.copyWith(
                  templateId: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                  name: '${tpl.name} (cópia)',
                  isPreset: false,
                  templateVersion: 1,
                );
                context.push('/modelos/editor', extra: copy);
              },
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_templates',
        backgroundColor: AppColors.azulBic,
        foregroundColor: Colors.white,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        onPressed: () {
          final base = state.templates.isNotEmpty
              ? state.templates[1 % state.templates.length]
              : null;
          if (base != null) {
            final fresh = base.copyWith(
              templateId: 'custom_${DateTime.now().millisecondsSinceEpoch}',
              name: 'Novo modelo personalizado',
              description: 'Folha criada sob medida no editor.',
              isPreset: false,
              templateVersion: 1,
            );
            context.push('/modelos/editor', extra: fresh);
          }
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Criar modelo'),
      ),
    );
  }
}

class _TemplateGalleryItem extends StatelessWidget {
  const _TemplateGalleryItem({
    required this.spec,
    required this.schoolName,
    required this.onEdit,
    required this.onDuplicate,
  });

  final TemplateSpec spec;
  final String schoolName;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.folha,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borda),
      ),
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Miniatura real da folha A4 sobre a prancheta.
              SizedBox(
                width: 96,
                child: PranchetaBackground(
                  padding: const EdgeInsets.all(8),
                  child: SheetLivePreview(
                    spec: spec,
                    schoolName: schoolName,
                    examTitle: spec.name,
                    subject: spec.header.subjectLabel,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(spec.name, style: textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      spec.page.isCompact
                          ? () {
                              final l = LayoutCalculator.calculate(spec);
                              final wCm = (l.cardWidthMm / 10)
                                  .toStringAsFixed(1)
                                  .replaceAll('.', ',');
                              final hCm = (l.cardHeightMm / 10)
                                  .toStringAsFixed(1)
                                  .replaceAll('.', ',');
                              return '${spec.totalQuestionCount} questões ($wCm × $hCm cm)';
                            }()
                          : '${spec.totalQuestionCount} questões'
                              '${spec.hasDiscursiveSection ? ' + discursiva' : ''}, '
                              'bolha ${spec.bubbleStyle.sizePreset.code}',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (spec.page.isCompact)
                          StatusTag.ok(spec.cardsPerPageLabel, compact: true)
                        else if (spec.paperSavingsPercent > 0)
                          StatusTag.ok(
                            '${spec.cardsPerPageLabel} (-${spec.paperSavingsPercent}% papel)',
                            compact: true,
                          )
                        else
                          StatusTag.neutral(spec.cardsPerPageLabel, compact: true),
                        if (spec.studentId.mode == StudentIdMode.qrPreprinted)
                          StatusTag.info('QR por aluno', compact: true),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 40),
                          ),
                          onPressed: onEdit,
                          child: const Text('Personalizar'),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 40),
                            foregroundColor: AppColors.grafite,
                          ),
                          onPressed: onDuplicate,
                          child: const Text('Duplicar'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
