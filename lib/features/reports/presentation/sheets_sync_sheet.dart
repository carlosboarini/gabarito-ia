import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import '../../../core/state/app_store.dart';
import '../../../core/widgets/status_tag.dart';
import '../export/file_export_helper.dart';
import '../export/xlsx_workbook_generator.dart';
import '../sheets/google_auth_service.dart';
import '../sheets/google_sheets_api_client.dart';
import '../sheets/google_sheets_exporter.dart';

Future<void> showSheetsSyncSheet(BuildContext context, String examId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.folha,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
    ),
    builder: (ctx) => _SheetsSyncSheet(examId: examId),
  );
}

class _SheetsSyncSheet extends ConsumerStatefulWidget {
  const _SheetsSyncSheet({required this.examId});
  final String examId;

  @override
  ConsumerState<_SheetsSyncSheet> createState() => _SheetsSyncSheetState();
}

class _SheetsSyncSheetState extends ConsumerState<_SheetsSyncSheet> {
  bool _syncing = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStoreProvider);
    final session = ref.watch(googleAuthSessionProvider);
    final exam = state.examById(widget.examId);
    if (exam == null) return const SizedBox.shrink();

    final cls = state.classById(exam.classId);
    final spec = TemplateSpec.fromJsonString(exam.templateSnapshotJson);
    final keys = state.keysForExam(exam.id);
    final subs = state.submissionsForExam(exam.id);
    final exportState = state.sheetExports[exam.id];

    final payload = cls != null
        ? GoogleSheetsExporter.buildPayload(
            exam: exam,
            schoolClass: cls,
            spec: spec,
            answerKey: keys,
            submissions: subs,
          )
        : null;

    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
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
                    'Google Sheets',
                    style: textTheme.titleLarge,
                  ),
                ),
                if (exportState != null)
                  exportState.lastSyncStatus == SheetSyncStatus.synced
                      ? StatusTag.ok('Sincronizada', compact: true)
                      : StatusTag.warning('Pendente', compact: true)
                else
                  StatusTag.neutral('Primeira exportação', compact: true),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              payload?.spreadsheetTitle ?? exam.title,
              style: textTheme.bodyMedium,
            ),
            if (exportState != null) ...[
              const SizedBox(height: 4),
              Text(
                'Último envio em ${DateFormat('dd/MM/yyyy HH:mm').format(exportState.lastSyncedAt)} (${exportState.syncedSubmissionCount} alunos)',
                style: AppTheme.tabular(textTheme.bodySmall!),
              ),
            ],
            const SizedBox(height: 16),
            if (payload != null) ...[
              Text('Estrutura das 3 abas geradas', style: textTheme.labelLarge),
              const SizedBox(height: 8),
              for (final tab in payload.tabs) ...[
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
                      Row(
                        children: [
                          const Icon(
                            Icons.tab_outlined,
                            size: 16,
                            color: AppColors.azulBic,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(tab.title, style: textTheme.titleMedium),
                          ),
                          Text(
                            '${tab.rows.length} linhas',
                            style: AppTheme.tabular(textTheme.bodySmall!),
                          ),
                        ],
                      ),
                      if (tab.formulasNote != null) ...[
                        const SizedBox(height: 4),
                        Text(tab.formulasNote!, style: textTheme.bodySmall),
                      ],
                      if (tab.conditionalFormattingNote != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          tab.conditionalFormattingNote!,
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
            const SizedBox(height: 6),
            Text(
              session != null
                  ? 'Conectado como ${session.email} (escopos mínimos: drive.file e spreadsheets).'
                  : 'Conecte sua conta Google para enviar direto à pasta Gabarito IA/ ou copie o CSV offline abaixo.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _syncing || payload == null
                  ? null
                  : () => _handleSync(
                        exam.id,
                        payload,
                        exportState?.googleSheetId,
                        session,
                      ),
              icon: _syncing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      session != null
                          ? Icons.cloud_upload_outlined
                          : Icons.login_rounded,
                    ),
              label: Text(
                session == null
                    ? 'Conectar conta Google e enviar'
                    : (exportState == null
                        ? 'Enviar para o Google Sheets'
                        : 'Atualizar planilha existente'),
              ),
            ),
            if (session == null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _syncing
                    ? null
                    : () async {
                        await ref
                            .read(appStoreProvider.notifier)
                            .markSheetSynced(exam.id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Status marcado como sincronizado (modo local).',
                            ),
                          ),
                        );
                      },
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: const Text('Simular envio local'),
              ),
            ],
            const SizedBox(height: 8),
            if (payload != null) ...[
              OutlinedButton.icon(
                onPressed: () async {
                  final csv = GoogleSheetsExporter.toCsv(payload.tabs.first);
                  await Clipboard.setData(ClipboardData(text: csv));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Resumo da Turma copiado em formato CSV (UTF-8).',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copiar CSV do resumo (offline)'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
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
          ],
        ),
      ),
    );
  }

  Future<void> _handleSync(
    String examId,
    GoogleSheetsPayload payload,
    String? existingSheetId,
    GoogleAuthSession? currentSession,
  ) async {
    setState(() => _syncing = true);
    try {
      var session = currentSession;
      if (session == null) {
        final auth = ref.read(googleAuthServiceProvider);
        session = await auth.signIn();
        if (session == null) return;
        ref.read(googleAuthSessionProvider.notifier).state = session;
        final profile = ref.read(appStoreProvider).profile;
        await ref
            .read(appStoreProvider.notifier)
            .updateProfile(profile.copyWith(googleEmail: session.email));
      }

      final client = ref.read(googleSheetsApiClientProvider);
      final result = await client.syncExam(
        accessToken: session.accessToken,
        payload: payload,
        existingSpreadsheetId: existingSheetId,
      );

      await ref.read(appStoreProvider.notifier).markSheetSynced(
            examId,
            spreadsheetId: result.spreadsheetId,
            spreadsheetUrl: result.spreadsheetUrl,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Planilha sincronizada com 3 abas na pasta Gabarito IA/.',
          ),
        ),
      );
    } on SpreadsheetDeletedException {
      if (!mounted) return;
      final recreate = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Planilha anterior não encontrada'),
          content: const Text(
            'A planilha vinculada foi excluída do Google Drive. Deseja criar uma nova planilha atualizada?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Criar nova planilha'),
            ),
          ],
        ),
      );
      if (recreate == true && mounted) {
        final s = ref.read(googleAuthSessionProvider);
        if (s != null) {
          await _handleSync(examId, payload, null, s);
        }
      }
    } on AuthExpiredException catch (e) {
      ref.read(googleAuthSessionProvider.notifier).state = null;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }
}
