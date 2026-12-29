import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import '../../../core/state/app_store.dart';
import '../../../core/widgets/status_tag.dart';
import '../../reports/export/student_report_pdf_generator.dart';
import '../../templates/presentation/widgets/sheet_live_preview.dart';
import 'widgets/rectified_scan_overlay.dart';

class ScanReviewScreen extends ConsumerStatefulWidget {
  const ScanReviewScreen({
    super.key,
    required this.examId,
    required this.submissionId,
  });

  final String examId;
  final String submissionId;

  @override
  ConsumerState<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

class _ScanReviewScreenState extends ConsumerState<ScanReviewScreen> {
  late Map<int, QuestionReadResult> _answers;
  late double _discursiveScore;
  bool _loaded = false;
  Uint8List? _rectifiedBytes;
  bool _showPhotoOverlay = true;

  void _ensureLoaded(Submission sub) {
    if (_loaded) return;
    _answers = Map<int, QuestionReadResult>.from(sub.answers);
    _discursiveScore = sub.discursiveScore;
    _loaded = true;
    final path = sub.warpedImagePath;
    if (path != null && path.isNotEmpty) {
      ref.read(scanImageStoreProvider).readRectifiedJpeg(path).then((bytes) {
        if (!mounted || bytes == null || bytes.isEmpty) return;
        setState(() => _rectifiedBytes = bytes);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStoreProvider);
    final exam = state.examById(widget.examId);
    final sub = state.submissions
        .where((s) => s.id == widget.submissionId)
        .firstOrNull;

    if (exam == null || sub == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Revisão')),
        body: const Center(child: Text('Leitura não encontrada.')),
      );
    }

    _ensureLoaded(sub);
    final cls = state.classById(exam.classId);
    final student = cls?.students
        .where((s) => s.id == sub.studentId)
        .firstOrNull;
    final spec = TemplateSpec.fromJsonString(exam.templateSnapshotJson);
    final keys = state.keysForExam(exam.id, paperSet: sub.paperSet);
    final keyMap = {for (final k in keys) k.questionNumber: k};
    final optionsBySection = <String, List<String>>{
      for (final s in spec.sections)
        if (s.isObjective) s.id: s.options ?? const ['A', 'B', 'C', 'D', 'E'],
    };

    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          student != null
              ? '${student.rollLabel} ${student.name}'
              : 'Revisar leitura',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (student != null)
            IconButton(
              tooltip: 'Boletim PDF',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: () async {
                final bytes = await StudentReportPdfGenerator.generate(
                  exam: exam,
                  spec: spec,
                  schoolName: state.profile.schoolName,
                  className: cls?.name ?? '',
                  student: student,
                  submission: sub.copyWith(
                    answers: _answers,
                    discursiveScore: _discursiveScore,
                  ),
                  answerKey: keys,
                  rectifiedImageJpeg: _rectifiedBytes,
                );
                if (!context.mounted) return;
                await Printing.layoutPdf(
                  name: 'Boletim_${student.rollLabel}_${exam.title}.pdf',
                  onLayout: (_) async => bytes,
                );
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (sub.status == SubmissionStatus.conflict) ...[
                  StatusTag.warning(
                    'Revisão necessária: há bolhas ambíguas ou duplas.',
                  ),
                  const SizedBox(height: 12),
                ],
                // Cartão retificado com overlay colorido sobre coordenadas reais.
                PranchetaBackground(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      if (_rectifiedBytes != null) ...[
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment<bool>(
                              value: true,
                              label: Text('Foto retificada'),
                            ),
                            ButtonSegment<bool>(
                              value: false,
                              label: Text('Esquema'),
                            ),
                          ],
                          selected: {_showPhotoOverlay},
                          onSelectionChanged: (sel) {
                            setState(() => _showPhotoOverlay = sel.first);
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 280),
                          child: _rectifiedBytes != null && _showPhotoOverlay
                              ? RectifiedScanOverlay(
                                  imageBytes: _rectifiedBytes!,
                                  spec: spec,
                                  answers: _answers,
                                  answerKey: keyMap,
                                )
                              : SheetLivePreview(
                                  spec: spec,
                                  showOnlySingleCard: true,
                                  schoolName: state.profile.schoolName,
                                  examTitle: exam.title,
                                  className: cls?.name ?? '',
                                  studentName: student != null
                                      ? '${student.rollLabel} ${student.name}'
                                      : null,
                                  overlayAnswers: _answers,
                                  overlayKey: keyMap,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    StatusTag.ok('Acerto', compact: true),
                    StatusTag.error('Erro', compact: true),
                    StatusTag.warning('Revisar / Gabarito', compact: true),
                  ],
                ),
                const SizedBox(height: 18),
                if (spec.hasDiscursiveSection) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.folha,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.borda),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Nota discursiva', style: textTheme.titleMedium),
                              Text(
                                'Soma automaticamente com as objetivas',
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: _discursiveScore > 0
                              ? () => setState(() => _discursiveScore -= 0.5)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline_rounded),
                        ),
                        Text(
                          _discursiveScore.toStringAsFixed(1).replaceAll('.', ','),
                          style: AppTheme.tabular(textTheme.titleLarge!),
                        ),
                        IconButton(
                          onPressed: _discursiveScore <
                                  (spec.sections
                                          .firstWhere((s) =>
                                              s.type ==
                                              SectionType.discursiveScore)
                                          .discursiveConfig
                                          ?.integerMax ??
                                      3)
                              ? () => setState(() => _discursiveScore += 0.5)
                              : null,
                          icon: const Icon(Icons.add_circle_outline_rounded),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                Text('Editar respostas detectadas', style: textTheme.titleLarge),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.folha,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.borda),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < keys.length; i++) ...[
                        _ReviewQuestionRow(
                          keyItem: keys[i],
                          read: _answers[keys[i].questionNumber],
                          options: optionsBySection[keys[i].sectionId] ??
                              const ['A', 'B', 'C', 'D', 'E'],
                          onSelect: (opt) {
                            setState(() {
                              _answers[keys[i].questionNumber] =
                                  QuestionReadResult(
                                state: BubbleReadState.marked,
                                selected: [opt],
                                confidence: 1.0,
                              );
                            });
                          },
                          onBlank: () {
                            setState(() {
                              _answers[keys[i].questionNumber] =
                                  const QuestionReadResult(
                                state: BubbleReadState.blank,
                                selected: [],
                                confidence: 1.0,
                              );
                            });
                          },
                        ),
                        if (i < keys.length - 1) const Divider(height: 1),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
            decoration: const BoxDecoration(
              color: AppColors.folha,
              border: Border(top: BorderSide(color: AppColors.borda)),
            ),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Nota atual', style: textTheme.bodySmall),
                    Text(
                      '${sub.totalScore.toStringAsFixed(1).replaceAll('.', ',')} / ${exam.maxScore.toStringAsFixed(0)}',
                      style: AppTheme.tabular(textTheme.titleLarge!),
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      final updated = sub.copyWith(
                        answers: _answers,
                        discursiveScore: _discursiveScore,
                        status: SubmissionStatus.edited,
                        manuallyEdited: true,
                      );
                      await ref
                          .read(appStoreProvider.notifier)
                          .upsertSubmission(updated);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Revisão salva e nota atualizada.'),
                        ),
                      );
                      Navigator.of(context).pop();
                    },
                    child: const Text('Salvar revisão'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewQuestionRow extends StatelessWidget {
  const _ReviewQuestionRow({
    required this.keyItem,
    required this.read,
    required this.options,
    required this.onSelect,
    required this.onBlank,
  });

  final AnswerKeyItem keyItem;
  final QuestionReadResult? read;
  final List<String> options;
  final ValueChanged<String> onSelect;
  final VoidCallback onBlank;

  @override
  Widget build(BuildContext context) {
    final isConflict = read?.state == BubbleReadState.multiple ||
        read?.state == BubbleReadState.ambiguous;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      color: isConflict ? AppColors.ambarFundo.withValues(alpha: 0.65) : null,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Q${keyItem.questionNumber.toString().padLeft(2, '0')}',
                  style: AppTheme.tabular(textTheme.titleMedium!),
                ),
                if (isConflict)
                  Text(
                    read?.state == BubbleReadState.multiple ? 'Dupla' : 'Fraca',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.ambarAtencao,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final opt in options)
                  () {
                    final selected = read?.selected.contains(opt) ?? false;
                    final isRight = keyItem.correctOptions.contains(opt);
                    Color bg = AppColors.folha;
                    Color border = AppColors.bordaForte;
                    Color fg = AppColors.tinta;

                    if (selected && isConflict) {
                      bg = AppColors.ambarAtencao;
                      border = AppColors.ambarAtencao;
                      fg = Colors.white;
                    } else if (selected && isRight) {
                      bg = AppColors.verdeAcerto;
                      border = AppColors.verdeAcerto;
                      fg = Colors.white;
                    } else if (selected && !isRight) {
                      bg = AppColors.vermelhoErro;
                      border = AppColors.vermelhoErro;
                      fg = Colors.white;
                    } else if (!selected && isRight && !keyItem.isAnnulled) {
                      border = AppColors.verdeAcerto;
                      fg = AppColors.verdeAcerto;
                    }

                    return InkWell(
                      onTap: () => onSelect(opt),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: bg,
                          border: Border.all(color: border, width: 1.3),
                        ),
                        child: Text(
                          opt,
                          style: textTheme.labelMedium?.copyWith(
                            color: fg,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Marcar em branco',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: onBlank,
            icon: const Icon(
              Icons.horizontal_rule_rounded,
              size: 18,
              color: AppColors.grafite,
            ),
          ),
        ],
      ),
    );
  }
}
