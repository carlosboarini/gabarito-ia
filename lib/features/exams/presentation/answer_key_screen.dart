import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import '../../../core/state/app_store.dart';
import '../../../core/widgets/status_tag.dart';
import '../../scanner/engine/omr_engine.dart';

class AnswerKeyScreen extends ConsumerStatefulWidget {
  const AnswerKeyScreen({super.key, required this.examId});

  final String examId;

  @override
  ConsumerState<AnswerKeyScreen> createState() => _AnswerKeyScreenState();
}

class _AnswerKeyScreenState extends ConsumerState<AnswerKeyScreen> {
  String _selectedSet = 'A';
  late List<AnswerKeyItem> _draft;
  bool _loaded = false;

  void _ensureLoaded(AppState state) {
    if (_loaded) return;
    _draft = state
        .keysForExam(widget.examId, paperSet: _selectedSet)
        .map((k) => k.copyWith())
        .toList();
    _loaded = true;
  }

  void _switchSet(AppState state, String set) {
    setState(() {
      _selectedSet = set;
      _draft = state
          .keysForExam(widget.examId, paperSet: set)
          .map((k) => k.copyWith())
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStoreProvider);
    final exam = state.examById(widget.examId);
    if (exam == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Gabarito')),
        body: const Center(child: Text('Prova não encontrada.')),
      );
    }
    _ensureLoaded(state);

    final spec = TemplateSpec.fromJsonString(exam.templateSnapshotJson);
    final subCount = state.submissionsForExam(exam.id).length;
    final optionsBySection = <String, List<String>>{
      for (final s in spec.sections)
        if (s.isObjective) s.id: s.options ?? const ['A', 'B', 'C', 'D', 'E'],
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gabarito oficial'),
      ),
      body: Column(
        children: [
          if (exam.paperSets.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Text('Caderno', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(width: 12),
                  for (final s in exam.paperSets) ...[
                    ChoiceChip(
                      label: Text('Caderno $s'),
                      selected: _selectedSet == s,
                      onSelected: (_) => _switchSet(state, s),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                foregroundColor: AppColors.azulBic,
                side: const BorderSide(color: AppColors.azulBic),
                backgroundColor: AppColors.azulBicFundo,
              ),
              onPressed: () => _scanTeacherKey(exam, spec),
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Escanear gabarito do professor'),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              itemCount: _draft.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (ctx, index) {
                final item = _draft[index];
                final opts =
                    optionsBySection[item.sectionId] ?? const ['A', 'B', 'C', 'D', 'E'];
                return Container(
                  color: item.isAnnulled
                      ? AppColors.ambarFundo.withValues(alpha: 0.65)
                      : AppColors.folha,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        child: Text(
                          'Q${item.questionNumber.toString().padLeft(2, '0')}',
                          style: AppTheme.tabular(
                            Theme.of(ctx).textTheme.titleMedium!,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final opt in opts)
                              _OptionBubble(
                                label: opt,
                                selected:
                                    !item.isAnnulled && item.correctOptions.contains(opt),
                                disabled: item.isAnnulled,
                                onTap: () {
                                  setState(() {
                                    _draft[index] = item.copyWith(
                                      correctOptions: [opt],
                                      isAnnulled: false,
                                    );
                                  });
                                },
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: item.isAnnulled
                            ? 'Reativar questão'
                            : 'Anular questão (ponto para todos)',
                        child: IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () {
                            setState(() {
                              _draft[index] = item.copyWith(
                                isAnnulled: !item.isAnnulled,
                              );
                            });
                          },
                          icon: Icon(
                            item.isAnnulled
                                ? Icons.undo_rounded
                                : Icons.block_rounded,
                            color: item.isAnnulled
                                ? AppColors.ambarAtencao
                                : AppColors.grafite,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
            decoration: const BoxDecoration(
              color: AppColors.folha,
              border: Border(top: BorderSide(color: AppColors.borda)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (subCount > 0) ...[
                  StatusTag.warning(
                    'Ao salvar, $subCount provas já corrigidas serão recalculadas.',
                  ),
                  const SizedBox(height: 10),
                ],
                FilledButton(
                  onPressed: () => _save(exam.id, subCount),
                  child: const Text('Salvar gabarito'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _scanTeacherKey(Exam exam, TemplateSpec spec) async {
    final choice = await showModalBottomSheet<String>(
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
                  'Escanear gabarito do professor',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Use uma folha preenchida deste modelo para preencher as respostas automaticamente.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(
                  Icons.camera_alt_outlined,
                  color: AppColors.azulBic,
                ),
                title: const Text('Fotografar gabarito'),
                subtitle: const Text('Abrir câmera e processar com Vision OMR'),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.azulBic,
                ),
                title: const Text('Escolher foto da galeria'),
                subtitle: const Text('Importar imagem PNG ou JPG do cartão'),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(
                  Icons.science_outlined,
                  color: AppColors.grafite,
                ),
                title: const Text('Simular leitura OMR (teste)'),
                subtitle: const Text('Gera folha preenchida e valida no motor'),
                onTap: () => Navigator.pop(ctx, 'simulate'),
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == null || !mounted) return;

    final engine = ref.read(omrEngineProvider);
    final profile = ref.read(appStoreProvider).profile;

    try {
      OmrScanResult result;
      if (choice == 'camera' || choice == 'gallery') {
        final picker = ImagePicker();
        final file = await picker.pickImage(
          source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        );
        if (file == null) return;
        final bytes = await file.readAsBytes();
        result = await engine.processImageBytes(
          imageBytes: bytes,
          exam: exam,
          spec: spec,
          tMarkThreshold: profile.tMarkThreshold,
          laplacianMinVar: profile.laplacianMinVar.clamp(25.0, 200.0),
        );
      } else {
        result = await engine.simulateScan(
          exam: exam,
          spec: spec,
          answerKey: _draft,
          targetStudent: const Student(
            id: 'teacher',
            classId: 'teacher',
            rollNumber: 0,
            studentRef: '000',
            name: 'Gabarito do Professor',
          ),
          scenario: SimulatedScanScenario.clean,
          scanAsTeacherKey: true,
          tMarkThreshold: profile.tMarkThreshold,
        );
      }

      if (!mounted) return;
      var readCount = 0;
      var reviewCount = 0;
      final updated = _draft.map((item) {
        final read = result.answers[item.questionNumber];
        if (read == null ||
            read.state == BubbleReadState.blank ||
            read.selected.isEmpty) {
          reviewCount++;
          return item;
        }
        if (read.state == BubbleReadState.multiple ||
            read.state == BubbleReadState.ambiguous) {
          reviewCount++;
        } else {
          readCount++;
        }
        return item.copyWith(
          correctOptions: [read.selected.first],
          isAnnulled: false,
        );
      }).toList();

      setState(() => _draft = updated);
      final suffix = reviewCount > 0
          ? ' ($reviewCount para revisar)'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$readCount questões lidas em ${result.processingTimeMs} ms$suffix. Revise e salve.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível ler o gabarito: $e')),
      );
    }
  }

  Future<void> _save(String examId, int subCount) async {
    if (subCount > 0) {
      final annulledCount = _draft.where((k) => k.isAnnulled).length;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Recalcular notas?'),
          content: Text(
            '$subCount provas já corrigidas serão atualizadas na hora'
            '${annulledCount > 0 ? ' ($annulledCount questão(ões) anulada(s) dando ponto a todos).' : '.'} '
            'Se existir planilha vinculada no Google Sheets, ela ficará marcada como pendente.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Salvar e recalcular'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    await ref.read(appStoreProvider.notifier).saveAnswerKeyAndRecalculate(
          examId: examId,
          updatedKeysForSet: _draft,
          paperSet: _selectedSet,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          subCount > 0
              ? 'Gabarito salvo e $subCount notas recalculadas.'
              : 'Gabarito salvo.',
        ),
      ),
    );
    Navigator.of(context).pop();
  }
}

class _OptionBubble extends StatelessWidget {
  const _OptionBubble({
    required this.label,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? AppColors.azulBic : AppColors.folha,
          border: Border.all(
            color: selected
                ? AppColors.azulBic
                : (disabled ? AppColors.borda : AppColors.bordaForte),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: selected
                    ? Colors.white
                    : (disabled ? AppColors.grafiteSuave : AppColors.tinta),
                fontWeight: FontWeight.w600,
              ),
        ),
      ),
    );
  }
}
