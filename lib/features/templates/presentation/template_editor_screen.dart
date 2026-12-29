import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/models/template_spec.dart';
import '../../../core/state/app_store.dart';
import '../../../core/widgets/status_tag.dart';
import '../../scanner/engine/qr_payload_codec.dart';
import '../domain/layout_calculator.dart';
import '../pdf/pdf_sheet_generator.dart';
import 'widgets/compact_print_dialog.dart';
import 'widgets/sheet_live_preview.dart';

/// Tela assinatura do Gabarito IA:
/// `FolhaViva` em tempo real sobre mesa pontilhada (`PranchetaBackground`) +
/// banner de Auto-Fit + painel modular em 4 abas + geração real de PDF vetorial.
class TemplateEditorScreen extends ConsumerStatefulWidget {
  const TemplateEditorScreen({super.key, required this.initialSpec});

  final TemplateSpec initialSpec;

  @override
  ConsumerState<TemplateEditorScreen> createState() =>
      _TemplateEditorScreenState();
}

class _TemplateEditorScreenState extends ConsumerState<TemplateEditorScreen>
    with SingleTickerProviderStateMixin {
  late TemplateSpec _spec;
  late TextEditingController _nameCtrl;
  late TextEditingController _subjectCtrl;
  late TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _spec = widget.initialSpec;
    _nameCtrl = TextEditingController(text: _spec.name);
    _subjectCtrl = TextEditingController(
      text: _spec.header.subjectLabel ?? 'NOME DA DISCIPLINA',
    );
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _subjectCtrl.dispose();
    _tabCtrl.dispose();
    super.dispose();
  }

  void _update(TemplateSpec next) {
    setState(() => _spec = next);
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(appStoreProvider).profile;
    final layout = LayoutCalculator.calculate(_spec);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Editor de folha'),
        actions: [
          TextButton(
            onPressed: _saveTemplate,
            child: const Text('Salvar'),
          ),
        ],
      ),
      body: Column(
        children: [
          // Metade superior: mesa pontilhada com a FolhaViva em proporção real.
          Expanded(
            flex: 5,
            child: PranchetaBackground(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: SheetLivePreview(
                        spec: _spec,
                        schoolName: profile.schoolName,
                        subject: _spec.header.subjectLabel,
                        examTitle: _nameCtrl.text.trim().isEmpty
                            ? 'Modelo de prova'
                            : _nameCtrl.text.trim(),
                        onTap: () => _openZoomPreview(profile.schoolName),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.zoom_in_rounded,
                        size: 16,
                        color: AppColors.grafite,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '${_spec.cardsPerPageLabel} (${(layout.cardWidthMm / 10).toStringAsFixed(1).replaceAll('.', ',')} × ${(layout.cardHeightMm / 10).toStringAsFixed(1).replaceAll('.', ',')} cm), ${_spec.totalQuestionCount} questões',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.tabular(textTheme.bodySmall!),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Banner dinâmico de Auto-Fit quando há estouro de espaço.
          if (layout.hasOverflow)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: const BoxDecoration(
                color: AppColors.vermelhoFundo,
                border: Border(
                  top: BorderSide(color: AppColors.vermelhoErro, width: 1),
                  bottom: BorderSide(color: AppColors.borda, width: 1),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: AppColors.vermelhoErro,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Não coube no cartão (faltam ${layout.overflowMm.toStringAsFixed(1)} mm)',
                          style: textTheme.labelLarge?.copyWith(
                            color: AppColors.vermelhoErro,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final sug in layout.suggestions)
                        ActionChip(
                          backgroundColor: AppColors.folha,
                          side: const BorderSide(color: AppColors.vermelhoErro),
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            sug.label,
                            style: textTheme.labelMedium?.copyWith(
                              color: AppColors.vermelhoErro,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: () => _update(sug.apply(_spec)),
                        ),
                    ],
                  ),
                ],
              ),
            )
          else if (layout.warnings.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: AppColors.ambarFundo,
              child: Text(
                layout.warnings.first,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.ambarAtencao,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),

          // Abas do editor modular.
          Container(
            decoration: const BoxDecoration(
              color: AppColors.folha,
              border: Border(
                top: BorderSide(color: AppColors.borda),
                bottom: BorderSide(color: AppColors.borda),
              ),
            ),
            child: TabBar(
              controller: _tabCtrl,
              labelColor: AppColors.azulBic,
              unselectedLabelColor: AppColors.grafite,
              indicatorColor: AppColors.azulBic,
              indicatorWeight: 2.5,
              labelStyle: textTheme.labelLarge?.copyWith(fontSize: 13),
              tabs: const [
                Tab(text: 'Página'),
                Tab(text: 'Identif.'),
                Tab(text: 'Seções'),
                Tab(text: 'Cabeç.'),
              ],
            ),
          ),

          Expanded(
            flex: 5,
            child: Material(
              color: AppColors.folha,
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  _buildPageTab(textTheme),
                  _buildIdentityTab(textTheme),
                  _buildSectionsTab(textTheme),
                  _buildHeaderTab(textTheme),
                ],
              ),
            ),
          ),

          // Rodapé fixo de ação.
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: const BoxDecoration(
              color: AppColors.folha,
              border: Border(top: BorderSide(color: AppColors.borda)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: layout.hasOverflow
                        ? null
                        : () => _previewPdf(profile.schoolName),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 19),
                    label: const Text('Visualizar PDF'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _saveTemplate,
                    child: const Text('Salvar modelo'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPageTab(TextTheme textTheme) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(labelText: 'Nome do modelo'),
          onChanged: (v) => _update(_spec.copyWith(name: v)),
        ),
        const SizedBox(height: 16),
        Text('Formato do gabarito', style: textTheme.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              showCheckmark: false,
              label: const Text('Recorte p/ prova'),
              selected: _spec.page.isCompact,
              onSelected: (_) {
                _update(
                  _spec.copyWith(
                    page: _spec.page.copyWith(
                      format: 'COMPACT',
                      widthMm: 80.0,
                      heightMm: 68.0,
                      cardsPerPage: 1,
                      cutLine: false,
                      outerMarginMm: 0.0,
                      cutGapMm: 0.0,
                      tightFiducials: true,
                    ),
                    fiducials: _spec.fiducials.copyWith(
                      sizeMm: 6.5,
                      quietZoneMm: 2.0,
                    ),
                    qr: _spec.qr.copyWith(sizeMm: 14.5, quietZoneMm: 1.5),
                    header: _spec.header.copyWith(
                      compact: true,
                      showSchoolName: false,
                      showInstructions: false,
                    ),
                  ),
                );
              },
            ),
            for (final next in const [1, 2, 4])
              ChoiceChip(
                showCheckmark: false,
                label: Text('$next por A4'),
                selected: !_spec.page.isCompact && _spec.page.cardsPerPage == next,
                onSelected: (_) {
                  _update(
                    _spec.copyWith(
                      page: _spec.page.copyWith(
                        format: 'A4',
                        widthMm: 210.0,
                        heightMm: 297.0,
                        cardsPerPage: next,
                        cutLine: next > 1,
                        outerMarginMm: next == 1 ? 10.0 : (next == 2 ? 8.0 : 6.0),
                        cutGapMm: next == 4 ? 4.0 : 6.0,
                      ),
                      fiducials: _spec.fiducials.copyWith(
                        sizeMm: next == 1 ? 10.0 : (next == 2 ? 8.5 : 7.0),
                        quietZoneMm: next == 1 ? 3.0 : (next == 2 ? 2.8 : 2.5),
                      ),
                      qr: _spec.qr.copyWith(
                        sizeMm: next == 1 ? 20.0 : (next == 2 ? 16.0 : 14.0),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Estilo visual', style: textTheme.labelLarge),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Clássico')),
            ButtonSegment(value: true, label: Text('Tabela escolar')),
          ],
          selected: {_spec.header.isSchoolTable},
          onSelectionChanged: (sel) {
            final useTable = sel.first;
            if (useTable) {
              final label = _subjectCtrl.text.trim().isEmpty
                  ? 'NOME DA DISCIPLINA'
                  : _subjectCtrl.text.trim();
              _update(
                _spec.copyWith(
                  page: _spec.page.copyWith(
                    format: 'COMPACT',
                    widthMm: 102.0,
                    heightMm: 58.0,
                    cardsPerPage: 1,
                    cutLine: false,
                    outerMarginMm: 0.0,
                    cutGapMm: 0.0,
                    tightFiducials: true,
                  ),
                  fiducials: _spec.fiducials.copyWith(
                    sizeMm: 6.0,
                    quietZoneMm: 1.8,
                  ),
                  qr: _spec.qr.copyWith(
                    enabled: false,
                    sizeMm: 14.5,
                    quietZoneMm: 1.5,
                  ),
                  header: _spec.header.copyWith(
                    style: 'school_table',
                    subjectLabel: label,
                    compact: true,
                    showSubject: true,
                    showTitle: false,
                    showSchoolName: false,
                    showInstructions: false,
                    fields: const [],
                  ),
                  studentId: _spec.studentId.copyWith(
                    mode: StudentIdMode.manualOnScan,
                  ),
                  bubbleStyle: _spec.bubbleStyle.copyWith(
                    labelPlacement: BubbleLabelPlacement.inside,
                  ),
                ),
              );
            } else {
              _update(
                _spec.copyWith(
                  header: _spec.header.copyWith(
                    style: 'classic',
                    showTitle: true,
                  ),
                  qr: _spec.qr.copyWith(enabled: true),
                ),
              );
            }
          },
        ),
        if (_spec.header.isSchoolTable) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _subjectCtrl,
            decoration: const InputDecoration(
              labelText: 'Nome da disciplina (topo)',
            ),
            onChanged: (v) => _update(
              _spec.copyWith(
                header: _spec.header.copyWith(subjectLabel: v),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('Colunas da tabela', style: textTheme.labelLarge),
          const SizedBox(height: 8),
          Builder(
            builder: (context) {
              final objIdx = _spec.sections.indexWhere((s) => s.isObjective);
              final curCols = objIdx >= 0
                  ? _spec.sections[objIdx].columns.clamp(1, 2)
                  : 2;
              return SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 1, label: Text('1 coluna')),
                  ButtonSegment(value: 2, label: Text('2 colunas')),
                ],
                selected: {curCols},
                onSelectionChanged: (sel) {
                  if (objIdx < 0) return;
                  final updated = [..._spec.sections];
                  updated[objIdx] = updated[objIdx].copyWith(columns: sel.first);
                  _update(_spec.copyWith(sections: updated));
                },
              );
            },
          ),
        ],
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Incluir QR Code'),
          subtitle: const Text(
            'Opcional em recortes; desative para um bloco mais baixo',
          ),
          value: _spec.qr.enabled,
          onChanged: (v) => _update(
            _spec.copyWith(qr: _spec.qr.copyWith(enabled: v)),
          ),
        ),
        if (!_spec.page.isCompact) ...[
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Marcadores próximos às bolhas'),
            subtitle: const Text('Aproxima os 4 cantos para recortar menor'),
            value: _spec.page.tightFiducials,
            onChanged: (v) => _update(
              _spec.copyWith(page: _spec.page.copyWith(tightFiducials: v)),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text('Tamanho das bolhas', style: textTheme.labelLarge),
        const SizedBox(height: 8),
        SegmentedButton<BubbleSizePreset>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: BubbleSizePreset.small, label: Text('P 3,4 mm')),
            ButtonSegment(value: BubbleSizePreset.medium, label: Text('M 4,2 mm')),
            ButtonSegment(value: BubbleSizePreset.large, label: Text('G 5,0 mm')),
          ],
          selected: {_spec.bubbleStyle.sizePreset},
          onSelectionChanged: (sel) {
            _update(
              _spec.copyWith(
                bubbleStyle: _spec.bubbleStyle.copyWith(sizePreset: sel.first),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Linha pontilhada de corte'),
          subtitle: const Text('Facilita recortar cartões em 2 ou 4 por A4'),
          value: _spec.page.cutLine,
          onChanged: _spec.page.cardsPerPage > 1
              ? (v) => _update(_spec.copyWith(page: _spec.page.copyWith(cutLine: v)))
              : null,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bolhas ovais'),
          subtitle: const Text('Mais espaço horizontal para a letra'),
          value: _spec.bubbleStyle.shape == BubbleShape.oval,
          onChanged: (v) => _update(
            _spec.copyWith(
              bubbleStyle: _spec.bubbleStyle.copyWith(
                shape: v ? BubbleShape.oval : BubbleShape.circle,
              ),
            ),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Letras no topo da coluna'),
          subtitle: const Text('Estilo ENEM, deixa o interior da bolha limpo'),
          value: _spec.bubbleStyle.labelPlacement == BubbleLabelPlacement.columnHeader,
          onChanged: (v) => _update(
            _spec.copyWith(
              bubbleStyle: _spec.bubbleStyle.copyWith(
                labelPlacement: v
                    ? BubbleLabelPlacement.columnHeader
                    : BubbleLabelPlacement.inside,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIdentityTab(TextTheme textTheme) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Como identificar o aluno', style: textTheme.labelLarge),
        const SizedBox(height: 8),
        for (final mode in StudentIdMode.values)
          InkWell(
            onTap: () => _update(
              _spec.copyWith(
                studentId: _spec.studentId.copyWith(
                  mode: mode,
                  rollDigits: mode == StudentIdMode.rollBubbles
                      ? (_spec.studentId.rollDigits ?? 2)
                      : null,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(
                    _spec.studentId.mode == mode
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: _spec.studentId.mode == mode
                        ? AppColors.azulBic
                        : AppColors.grafite,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(mode.label, style: textTheme.bodyLarge),
                        Text(
                          switch (mode) {
                            StudentIdMode.qrPreprinted =>
                              'Gera 1 cartão por aluno com nome e QR pronto.',
                            StudentIdMode.rollBubbles =>
                              'Cartão genérico para fotocópia com bolhas numéricas.',
                            StudentIdMode.manualOnScan =>
                              'Mais espaço para questões; escolha o aluno após ler.',
                          },
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_spec.studentId.mode == StudentIdMode.rollBubbles) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Text('Dígitos de chamada', style: textTheme.labelLarge),
              const Spacer(),
              IconButton(
                onPressed: (_spec.studentId.rollDigits ?? 2) > 1
                    ? () => _update(
                          _spec.copyWith(
                            studentId: _spec.studentId.copyWith(
                              rollDigits: (_spec.studentId.rollDigits ?? 2) - 1,
                            ),
                          ),
                        )
                    : null,
                icon: const Icon(Icons.remove_circle_outline_rounded),
              ),
              Text(
                '${_spec.studentId.rollDigits ?? 2}',
                style: AppTheme.tabular(textTheme.titleMedium!),
              ),
              IconButton(
                onPressed: (_spec.studentId.rollDigits ?? 2) < 6
                    ? () => _update(
                          _spec.copyWith(
                            studentId: _spec.studentId.copyWith(
                              rollDigits: (_spec.studentId.rollDigits ?? 2) + 1,
                            ),
                          ),
                        )
                    : null,
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
            ],
          ),
        ],
        const Divider(height: 24),
        Text('Versões de caderno (A, B, C)', style: textTheme.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final code in ['A', 'B', 'C', 'D'])
              FilterChip(
                label: Text('Caderno $code'),
                selected: _spec.paperSets.contains(code),
                onSelected: (sel) {
                  final next = [..._spec.paperSets];
                  if (sel && !next.contains(code)) {
                    next.add(code);
                    next.sort();
                  } else if (!sel && next.length > 1) {
                    next.remove(code);
                  }
                  _update(_spec.copyWith(paperSets: next));
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionsTab(TextTheme textTheme) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (var i = 0; i < _spec.sections.length; i++) ...[
          _SectionEditorTile(
            section: _spec.sections[i],
            canDelete: _spec.sections.length > 1,
            onChanged: (updated) {
              final nextList = [..._spec.sections];
              nextList[i] = updated;
              _update(_spec.copyWith(sections: _renumberSections(nextList)));
            },
            onDelete: () {
              final nextList = [..._spec.sections]..removeAt(i);
              _update(_spec.copyWith(sections: _renumberSections(nextList)));
            },
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () {
                final nextStart = _spec.totalQuestionCount + 1;
                final newSec = SectionSpec(
                  id: 'sec_mcq_${DateTime.now().millisecondsSinceEpoch}',
                  title: 'Objetivas extras',
                  type: SectionType.mcq,
                  startQuestionNumber: nextStart,
                  questionCount: 5,
                  options: const ['A', 'B', 'C', 'D', 'E'],
                  columns: 1,
                  weightCorrect: 1.0,
                  weightWrong: 0.0,
                );
                _update(_spec.copyWith(sections: [..._spec.sections, newSec]));
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Seção A–E'),
            ),
            OutlinedButton.icon(
              onPressed: () {
                final nextStart = _spec.totalQuestionCount + 1;
                final newSec = SectionSpec(
                  id: 'sec_vf_${DateTime.now().millisecondsSinceEpoch}',
                  title: 'Verdadeiro ou falso',
                  type: SectionType.trueFalse,
                  startQuestionNumber: nextStart,
                  questionCount: 5,
                  options: const ['V', 'F'],
                  columns: 1,
                  weightCorrect: 0.5,
                  weightWrong: 0.0,
                );
                _update(_spec.copyWith(sections: [..._spec.sections, newSec]));
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Seção V/F'),
            ),
            if (!_spec.hasDiscursiveSection)
              OutlinedButton.icon(
                onPressed: () {
                  final newSec = SectionSpec(
                    id: 'sec_disc_${DateTime.now().millisecondsSinceEpoch}',
                    title: 'Nota discursiva',
                    type: SectionType.discursiveScore,
                    columns: 1,
                    discursiveConfig: const DiscursiveConfig(
                      integerMin: 0,
                      integerMax: 3,
                      decimalValues: [0.0, 0.5],
                      label: 'Discursiva 0,0–3,0 (uso do professor)',
                    ),
                  );
                  _update(_spec.copyWith(sections: [..._spec.sections, newSec]));
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nota discursiva'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildHeaderTab(TextTheme textTheme) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_spec.header.isSchoolTable) ...[
          TextField(
            controller: _subjectCtrl,
            decoration: const InputDecoration(
              labelText: 'Nome da disciplina (topo)',
            ),
            onChanged: (v) => _update(
              _spec.copyWith(
                header: _spec.header.copyWith(subjectLabel: v),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Incluir QR Code'),
          subtitle: const Text(
            'Opcional em recortes; desative para manter o bloco mais baixo',
          ),
          value: _spec.qr.enabled,
          onChanged: (v) => _update(
            _spec.copyWith(qr: _spec.qr.copyWith(enabled: v)),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Nome da escola'),
          value: _spec.header.showSchoolName,
          onChanged: (v) => _update(
            _spec.copyWith(header: _spec.header.copyWith(showSchoolName: v)),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Título da avaliação'),
          value: _spec.header.showTitle,
          onChanged: (v) => _update(
            _spec.copyWith(header: _spec.header.copyWith(showTitle: v)),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Cabeçalho compacto'),
          subtitle: const Text('Libera espaço vertical para mais questões'),
          value: _spec.header.compact,
          onChanged: (v) => _update(
            _spec.copyWith(header: _spec.header.copyWith(compact: v)),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Instruções de preenchimento'),
          value: _spec.header.showInstructions,
          onChanged: (v) => _update(
            _spec.copyWith(header: _spec.header.copyWith(showInstructions: v)),
          ),
        ),
        const SizedBox(height: 8),
        StatusTag.info(
          '4 marcadores ArUco (ID 0..3) ficam sempre protegidos com zona branca. QR Code é opcional.',
        ),
      ],
    );
  }

  List<SectionSpec> _renumberSections(List<SectionSpec> sections) {
    var cursor = 1;
    return [
      for (final s in sections)
        if (s.isObjective)
          () {
            final updated = s.copyWith(startQuestionNumber: cursor);
            cursor += s.questionCount ?? 0;
            return updated;
          }()
        else
          s,
    ];
  }

  void _openZoomPreview(String schoolName) {
    final layout = LayoutCalculator.calculate(_spec);
    final snapshot = _spec.copyWith(computedLayout: layout.computedLayout);
    final hash6 = QrPayloadCodec.computeTemplateHash6(snapshot.toJsonString());
    final qrRaw = QrPayloadCodec.encode(
      examId8: 'a1b2c3d4',
      tplHash6: hash6,
      paperSet: _spec.paperSets.first,
      studentRef: '',
    );
    openCompactPrintPreview(
      context,
      spec: snapshot,
      schoolName: schoolName,
      examTitle: _nameCtrl.text.trim().isEmpty ? _spec.name : _nameCtrl.text.trim(),
      className: '9º Ano B',
      subject: _spec.header.subjectLabel,
      qrPayloadRaw: qrRaw,
      exportFileBaseName: _spec.templateId,
    );
  }

  Future<void> _previewPdf(String schoolName) async {
    try {
      final layout = LayoutCalculator.calculate(_spec);
      final snapshot = _spec.copyWith(computedLayout: layout.computedLayout);
      final hash6 = QrPayloadCodec.computeTemplateHash6(snapshot.toJsonString());
      final bytes = await PdfSheetGenerator.generate(
        spec: snapshot,
        examCode8: 'a1b2c3d4',
        tplHash6: hash6,
        examTitle: _nameCtrl.text.trim().isEmpty ? _spec.name : _nameCtrl.text.trim(),
        schoolName: schoolName,
        subject: _spec.header.isSchoolTable
            ? (_spec.header.subjectLabel ?? 'NOME DA DISCIPLINA')
            : 'Matemática',
        className: '9º Ano B',
      );
      if (!mounted) return;
      await Printing.layoutPdf(
        name: '${_spec.templateId}.pdf',
        onLayout: (_) async => bytes,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível gerar o PDF: $e')),
      );
    }
  }

  Future<void> _saveTemplate() async {
    final name = _nameCtrl.text.trim().isEmpty
        ? 'Modelo personalizado'
        : _nameCtrl.text.trim();
    final saved = _spec.copyWith(
      name: name,
      isPreset: false,
      templateId: _spec.isPreset
          ? 'custom_${DateTime.now().millisecondsSinceEpoch}'
          : _spec.templateId,
    );
    await ref.read(appStoreProvider.notifier).saveTemplate(saved);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Modelo salvo na sua biblioteca.')),
    );
    Navigator.of(context).pop();
  }
}

class _SectionEditorTile extends StatelessWidget {
  const _SectionEditorTile({
    required this.section,
    required this.canDelete,
    required this.onChanged,
    required this.onDelete,
  });

  final SectionSpec section;
  final bool canDelete;
  final ValueChanged<SectionSpec> onChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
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
              Expanded(
                child: Text(
                  section.title,
                  style: textTheme.titleMedium,
                ),
              ),
              Text(
                section.type.label,
                style: textTheme.bodySmall,
              ),
              if (canDelete)
                IconButton(
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: AppColors.grafite,
                  ),
                ),
            ],
          ),
          if (section.isObjective) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Questões:', style: textTheme.bodySmall),
                    IconButton(
                      onPressed: (section.questionCount ?? 1) > 1
                          ? () => onChanged(
                                section.copyWith(
                                  questionCount: (section.questionCount ?? 1) - 1,
                                ),
                              )
                          : null,
                      icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                    ),
                    Text(
                      '${section.questionCount ?? 0}',
                      style: AppTheme.tabular(textTheme.titleMedium!),
                    ),
                    IconButton(
                      onPressed: () => onChanged(
                        section.copyWith(
                          questionCount: (section.questionCount ?? 0) + 1,
                        ),
                      ),
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Colunas:', style: textTheme.bodySmall),
                    IconButton(
                      onPressed: section.columns > 1
                          ? () => onChanged(
                                section.copyWith(columns: section.columns - 1),
                              )
                          : null,
                      icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                    ),
                    Text(
                      '${section.columns}',
                      style: AppTheme.tabular(textTheme.titleMedium!),
                    ),
                    IconButton(
                      onPressed: section.columns < 4
                          ? () => onChanged(
                                section.copyWith(columns: section.columns + 1),
                              )
                          : null,
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                    ),
                  ],
                ),
              ],
            ),
            if (section.type == SectionType.mcq)
              Wrap(
                spacing: 6,
                children: [
                  for (final preset in const [
                    ['A', 'B', 'C'],
                    ['A', 'B', 'C', 'D'],
                    ['A', 'B', 'C', 'D', 'E'],
                  ])
                    ChoiceChip(
                      label: Text('${preset.first}–${preset.last}'),
                      selected:
                          (section.options ?? const []).length == preset.length,
                      onSelected: (_) => onChanged(section.copyWith(options: preset)),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
