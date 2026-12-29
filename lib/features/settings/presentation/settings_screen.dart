import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/state/app_store.dart';
import '../../../core/widgets/status_tag.dart';
import '../../reports/export/file_export_helper.dart';
import '../../reports/sheets/google_auth_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late TextEditingController _schoolCtrl;
  late TextEditingController _teacherCtrl;
  late TextEditingController _subjectCtrl;
  bool _syncedControllers = false;
  bool _connectingGoogle = false;

  @override
  void dispose() {
    _schoolCtrl.dispose();
    _teacherCtrl.dispose();
    _subjectCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(appStoreProvider).profile;
    final session = ref.watch(googleAuthSessionProvider);
    final storage = ref.watch(localStorageRepositoryProvider);
    if (!_syncedControllers) {
      _schoolCtrl = TextEditingController(text: profile.schoolName);
      _teacherCtrl = TextEditingController(text: profile.teacherName);
      _subjectCtrl = TextEditingController(text: profile.defaultSubject);
      _syncedControllers = true;
    }

    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        children: [
          Text('Cabeçalho padrão das folhas', style: textTheme.titleLarge),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.folha,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borda),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _schoolCtrl,
                  decoration: const InputDecoration(labelText: 'Nome da escola'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _teacherCtrl,
                  decoration: const InputDecoration(labelText: 'Nome do professor'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _subjectCtrl,
                  decoration: const InputDecoration(labelText: 'Disciplina padrão'),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    await ref.read(appStoreProvider.notifier).updateProfile(
                          profile.copyWith(
                            schoolName: _schoolCtrl.text.trim(),
                            teacherName: _teacherCtrl.text.trim(),
                            defaultSubject: _subjectCtrl.text.trim(),
                          ),
                        );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Cabeçalho padrão atualizado.'),
                      ),
                    );
                  },
                  child: const Text('Salvar dados'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          Text('Conta Google para Sheets', style: textTheme.titleLarge),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.folha,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borda),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        session?.email ??
                            (profile.isGoogleConnected
                                ? profile.googleEmail!
                                : 'Nenhuma conta conectada'),
                        style: textTheme.titleMedium,
                      ),
                    ),
                    if (session != null)
                      StatusTag.ok('OAuth ativo', compact: true)
                    else if (profile.isGoogleConnected)
                      StatusTag.warning('Sem token', compact: true)
                    else
                      StatusTag.neutral('Opcional', compact: true),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Banco local: ${storage.engineLabel}. A conta Google só é usada ao importar turmas ou sincronizar planilhas (drive.file + spreadsheets).',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _connectingGoogle
                      ? null
                      : () async {
                          final auth = ref.read(googleAuthServiceProvider);
                          if (session != null || profile.isGoogleConnected) {
                            await auth.signOut();
                            ref.read(googleAuthSessionProvider.notifier).state =
                                null;
                            await ref
                                .read(appStoreProvider.notifier)
                                .updateProfile(
                                  profile.copyWith(clearGoogleEmail: true),
                                );
                            return;
                          }
                          setState(() => _connectingGoogle = true);
                          try {
                            final next = await auth.signIn();
                            if (next != null) {
                              ref
                                  .read(googleAuthSessionProvider.notifier)
                                  .state = next;
                              await ref
                                  .read(appStoreProvider.notifier)
                                  .updateProfile(
                                    profile.copyWith(googleEmail: next.email),
                                  );
                            }
                          } catch (e) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('$e')),
                            );
                          } finally {
                            if (mounted) {
                              setState(() => _connectingGoogle = false);
                            }
                          }
                        },
                  child: Text(
                    _connectingGoogle
                        ? 'Conectando...'
                        : (session != null || profile.isGoogleConnected
                            ? 'Desconectar conta Google'
                            : 'Conectar conta Google'),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          Text('Calibração do scanner', style: textTheme.titleLarge),
          const SizedBox(height: 10),
          Material(
            color: AppColors.folha,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: AppColors.borda),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Salvar automaticamente leitura limpa'),
                    value: profile.autoSaveOnCleanScan,
                    onChanged: (v) => ref
                        .read(appStoreProvider.notifier)
                        .updateProfile(profile.copyWith(autoSaveOnCleanScan: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Som ao capturar cartão'),
                    value: profile.soundEnabled,
                    onChanged: (v) => ref
                        .read(appStoreProvider.notifier)
                        .updateProfile(profile.copyWith(soundEnabled: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Vibração ao alinhar marcadores'),
                    value: profile.hapticsEnabled,
                    onChanged: (v) => ref
                        .read(appStoreProvider.notifier)
                        .updateProfile(profile.copyWith(hapticsEnabled: v)),
                  ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      Text(
                        'Sensibilidade de marcação (T_MARK)',
                        style: textTheme.bodyMedium?.copyWith(color: AppColors.tinta),
                      ),
                      const Spacer(),
                      Text(
                        profile.tMarkThreshold.toStringAsFixed(2),
                        style: AppTheme.tabular(textTheme.titleMedium!),
                      ),
                    ],
                  ),
                  Slider(
                    value: profile.tMarkThreshold,
                    min: 0.18,
                    max: 0.42,
                    divisions: 12,
                    activeColor: AppColors.azulBic,
                    onChanged: (v) => ref
                        .read(appStoreProvider.notifier)
                        .updateProfile(profile.copyWith(tMarkThreshold: v)),
                  ),
                  Text(
                    'Valores menores captam lápis mais claro; valores maiores evitam ruído de borracha.',
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),
          Text('Backup offline do dispositivo', style: textTheme.titleLarge),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.folha,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borda),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Exporte um arquivo JSON com todas as turmas, modelos, provas e notas para transferir para outro aparelho sem nuvem.',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final json =
                        ref.read(appStoreProvider.notifier).exportBackupJson();
                    final now = DateTime.now();
                    final dateStamp =
                        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
                    final saved = await exportBinaryFile(
                      filename: 'gabarito_ia_backup_$dateStamp.json',
                      bytes: Uint8List.fromList(utf8.encode(json)),
                      mimeType: 'application/json',
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Backup exportado: $saved'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('Exportar backup (.json)'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _openRestoreBackupSheet(context),
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: const Text('Restaurar backup (JSON)'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () async {
              await ref.read(appStoreProvider.notifier).resetDemoData();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Dados de exemplo restaurados.')),
              );
            },
            icon: const Icon(Icons.restore_rounded, size: 18),
            label: const Text('Restaurar dados de exemplo'),
          ),
        ],
      ),
    );
  }

  Future<void> _openRestoreBackupSheet(BuildContext context) async {
    final ctrl = TextEditingController();
    var restoring = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.folha,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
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
                  'Restaurar backup (JSON)',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'Cole abaixo o conteúdo completo de um arquivo gabarito_ia_backup_*.json. Os dados atuais serão substituídos.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Conteúdo JSON do backup',
                    hintText: '{"schema": "gabarito_ia_backup_v1", ...}',
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: restoring
                      ? null
                      : () async {
                          if (ctrl.text.trim().isEmpty) return;
                          setModalState(() => restoring = true);
                          try {
                            await ref
                                .read(appStoreProvider.notifier)
                                .importBackupJson(ctrl.text);
                            if (!ctx.mounted) return;
                            Navigator.pop(ctx);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Backup restaurado com sucesso.',
                                ),
                              ),
                            );
                          } catch (e) {
                            if (!ctx.mounted) return;
                            setModalState(() => restoring = false);
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text('$e')),
                            );
                          }
                        },
                  child: Text(
                    restoring ? 'Restaurando...' : 'Restaurar dados',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    ctrl.dispose();
  }
}
