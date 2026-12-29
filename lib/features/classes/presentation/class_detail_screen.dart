import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/state/app_store.dart';
import '../../../core/widgets/status_tag.dart';

class ClassDetailScreen extends ConsumerWidget {
  const ClassDetailScreen({super.key, required this.classId});

  final String classId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStoreProvider);
    final cls = state.classById(classId);
    if (cls == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Turma')),
        body: const Center(child: Text('Turma não encontrada.')),
      );
    }

    final students = [...cls.students]
      ..sort((a, b) => a.rollNumber.compareTo(b.rollNumber));
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(cls.name),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Row(
            children: [
              Text(
                '${cls.activeStudents.length} ativos de ${students.length}',
                style: AppTheme.tabular(textTheme.bodyMedium!),
              ),
              const Spacer(),
              if (cls.sourceSheetId != null)
                StatusTag.ok('Google Sheets', compact: true),
            ],
          ),
          const SizedBox(height: 14),
          Material(
            color: AppColors.folha,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: AppColors.borda),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < students.length; i++) ...[
                  ListTile(
                    leading: Text(
                      students[i].rollLabel,
                      style: AppTheme.tabular(
                        textTheme.titleMedium!.copyWith(
                          color: students[i].active
                              ? AppColors.tinta
                              : AppColors.grafiteSuave,
                        ),
                      ),
                    ),
                    title: Text(
                      students[i].name,
                      style: textTheme.bodyLarge?.copyWith(
                        decoration: students[i].active
                            ? null
                            : TextDecoration.lineThrough,
                        color: students[i].active
                            ? AppColors.tinta
                            : AppColors.grafiteSuave,
                      ),
                    ),
                    subtitle: students[i].email != null
                        ? Text(students[i].email!, style: textTheme.bodySmall)
                        : null,
                    trailing: Switch(
                      value: students[i].active,
                      onChanged: (_) => ref
                          .read(appStoreProvider.notifier)
                          .toggleStudentActive(cls.id, students[i].id),
                    ),
                  ),
                  if (i < students.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_class_detail',
        backgroundColor: AppColors.azulBic,
        foregroundColor: Colors.white,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        onPressed: () => _addStudentsDialog(context, ref),
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('Adicionar alunos'),
      ),
    );
  }

  Future<void> _addStudentsDialog(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Adicionar alunos'),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'Um nome por linha',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              await ref
                  .read(appStoreProvider.notifier)
                  .addStudentsFromLines(classId, ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Adicionar'),
          ),
        ],
      ),
    );
  }
}
