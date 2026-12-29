import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/models/classroom_models.dart';
import '../../../core/state/app_store.dart';
import '../../../core/widgets/status_tag.dart';
import '../../reports/sheets/google_auth_service.dart';
import '../../reports/sheets/google_sheets_api_client.dart';

class ClassesScreen extends ConsumerWidget {
  const ClassesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStoreProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Turmas')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Text('Suas turmas e listas', style: textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text(
            'Cole os nomes da chamada ou importe direto de uma planilha do Google Sheets.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openPasteModal(context, ref),
                  icon: const Icon(Icons.content_paste_outlined, size: 18),
                  label: const Text('Colar lista'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openSheetsImportModal(context, ref),
                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                  label: const Text('Google Sheets'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: AppColors.folha,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borda),
            ),
            child: Column(
              children: [
                for (var i = 0; i < state.classes.length; i++) ...[
                  _ClassLedgerRow(schoolClass: state.classes[i]),
                  if (i < state.classes.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_classes',
        backgroundColor: AppColors.azulBic,
        foregroundColor: Colors.white,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        onPressed: () => _openPasteModal(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nova turma'),
      ),
    );
  }

  Future<void> _openPasteModal(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final subjectCtrl = TextEditingController(
      text: ref.read(appStoreProvider).profile.defaultSubject,
    );
    final namesCtrl = TextEditingController();

    final created = await showModalBottomSheet<SchoolClass>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.folha,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (ctx) => Padding(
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
              Text('Nova turma', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nome da turma',
                  hintText: 'Ex.: 7º Ano C',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: subjectCtrl,
                decoration: const InputDecoration(labelText: 'Disciplina'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: namesCtrl,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Lista de alunos (um por linha)',
                  hintText: 'Ana Clara\nBruno Martins\nCamila Souza',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  if (nameCtrl.text.trim().isEmpty) return;
                  final names = namesCtrl.text
                      .split('\n')
                      .map((l) => l.trim())
                      .where((l) => l.isNotEmpty)
                      .toList();
                  final cls = await ref
                      .read(appStoreProvider.notifier)
                      .createClass(
                        name: nameCtrl.text,
                        academicYear: DateTime.now().year,
                        subject: subjectCtrl.text,
                        initialStudentNames: names,
                      );
                  if (ctx.mounted) Navigator.pop(ctx, cls);
                },
                child: const Text('Criar turma'),
              ),
            ],
          ),
        ),
      ),
    );

    if (created != null && context.mounted) {
      context.push('/turmas/${created.id}');
    }
  }

  Future<void> _openSheetsImportModal(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final linkCtrl = TextEditingController(
      text: 'https://docs.google.com/spreadsheets/d/1ListaChamada2027/edit',
    );
    var availableTabs = ['Chamada 1º Bim', 'Lista Geral'];
    var selectedTab = availableTabs.first;
    var previewTitle = '6º Ano A (Sheets)';
    var previewNames = [
      'Amanda Oliveira',
      'Bernardo Santos',
      'Cecília Andrade',
      'Davi Pereira',
      'Ester Fernandes',
      'Fernando Melo',
    ];
    var loadingSheet = false;
    String? sheetError;

    final imported = await showModalBottomSheet<SchoolClass>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.folha,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final session = ref.read(googleAuthSessionProvider);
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
                  Text(
                    'Importar do Google Sheets',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    session != null
                        ? 'Conectado como ${session.email} (escopos: drive.file e spreadsheets).'
                        : 'Conecte sua conta Google em Ajustes para ler planilhas reais. Abaixo você pode testar com uma prévia local.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: linkCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Link ou ID da planilha',
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (session != null)
                    OutlinedButton.icon(
                      onPressed: loadingSheet
                          ? null
                          : () async {
                              setModalState(() {
                                loadingSheet = true;
                                sheetError = null;
                              });
                              try {
                                final preview = await ref
                                    .read(googleSheetsApiClientProvider)
                                    .importClass(
                                      accessToken: session.accessToken,
                                      spreadsheetUrlOrId: linkCtrl.text,
                                    );
                                setModalState(() {
                                  availableTabs = preview.tabs;
                                  selectedTab = preview.selectedTab;
                                  previewTitle = preview.spreadsheetTitle;
                                  previewNames = preview.students
                                      .map((s) => s.name)
                                      .toList();
                                });
                              } catch (e) {
                                setModalState(() => sheetError = '$e');
                              } finally {
                                setModalState(() => loadingSheet = false);
                              }
                            },
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: Text(
                        loadingSheet
                            ? 'Lendo planilha...'
                            : 'Ler abas da planilha',
                      ),
                    ),
                  if (sheetError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      sheetError!,
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: AppColors.vermelhoErro,
                          ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: availableTabs.contains(selectedTab)
                        ? selectedTab
                        : availableTabs.first,
                    decoration: const InputDecoration(labelText: 'Aba'),
                    items: [
                      for (final tab in availableTabs)
                        DropdownMenuItem(value: tab, child: Text(tab)),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => selectedTab = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.papel,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.borda),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Prévia detectada (${previewNames.length} alunos)',
                          style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                                color: AppColors.tinta,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 6),
                        for (var i = 0;
                            i < previewNames.length && i < 8;
                            i++)
                          Text(
                            '${(i + 1).toString().padLeft(2, '0')}  ${previewNames[i]}',
                            style: AppTheme.tabular(
                              Theme.of(ctx).textTheme.bodySmall!,
                            ),
                          ),
                        if (previewNames.length > 8)
                          Text(
                            '... e mais ${previewNames.length - 8} alunos.',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: previewNames.isEmpty
                        ? null
                        : () async {
                            final cls = await ref
                                .read(appStoreProvider.notifier)
                                .createClass(
                                  name: previewTitle,
                                  academicYear: DateTime.now().year,
                                  subject: ref
                                      .read(appStoreProvider)
                                      .profile
                                      .defaultSubject,
                                  initialStudentNames: previewNames,
                                  sourceSheetId:
                                      GoogleSheetsApiClient.extractSpreadsheetId(
                                            linkCtrl.text,
                                          ) ??
                                          '1ListaChamada2027',
                                  sourceSheetTab: selectedTab,
                                );
                            if (ctx.mounted) Navigator.pop(ctx, cls);
                          },
                    child: Text('Importar ${previewNames.length} alunos'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (imported != null && context.mounted) {
      context.push('/turmas/${imported.id}');
    }
  }
}

class _ClassLedgerRow extends StatelessWidget {
  const _ClassLedgerRow({required this.schoolClass});

  final SchoolClass schoolClass;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: () => context.push('/turmas/${schoolClass.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${schoolClass.name} (${schoolClass.academicYear})',
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${schoolClass.activeStudents.length} alunos ativos',
                    style: AppTheme.tabular(textTheme.bodySmall!),
                  ),
                  const SizedBox(height: 8),
                  if (schoolClass.sourceSheetId != null)
                    StatusTag.ok('Vinculada ao Google Sheets', compact: true)
                  else
                    StatusTag.neutral('Local no dispositivo', compact: true),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.grafite),
          ],
        ),
      ),
    );
  }
}
