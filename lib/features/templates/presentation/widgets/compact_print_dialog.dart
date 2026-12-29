import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/models/template_spec.dart';
import '../../../reports/export/file_export_helper.dart';
import '../../domain/layout_calculator.dart';
import 'sheet_live_preview.dart';

/// Abre o cartão em fundo branco puro com QR Code real e botão "Salvar PNG",
/// pronto para tirar print no celular ou colar em um canto pequeno da prova.
Future<void> openCompactPrintPreview(
  BuildContext context, {
  required TemplateSpec spec,
  required String schoolName,
  required String examTitle,
  required String className,
  String? subject,
  required String qrPayloadRaw,
  required String exportFileBaseName,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _CompactPrintDialog(
      spec: spec,
      schoolName: schoolName,
      examTitle: examTitle,
      className: className,
      subject: subject,
      qrPayloadRaw: qrPayloadRaw,
      exportFileBaseName: exportFileBaseName,
    ),
  );
}

class _CompactPrintDialog extends StatefulWidget {
  const _CompactPrintDialog({
    required this.spec,
    required this.schoolName,
    required this.examTitle,
    required this.className,
    this.subject,
    required this.qrPayloadRaw,
    required this.exportFileBaseName,
  });

  final TemplateSpec spec;
  final String schoolName;
  final String examTitle;
  final String className;
  final String? subject;
  final String qrPayloadRaw;
  final String exportFileBaseName;

  @override
  State<_CompactPrintDialog> createState() => _CompactPrintDialogState();
}

class _CompactPrintDialogState extends State<_CompactPrintDialog> {
  final GlobalKey _boundaryKey = GlobalKey();
  bool _saving = false;

  Future<void> _savePng() async {
    setState(() => _saving = true);
    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final ui.Image image = await boundary.toImage(pixelRatio: 4.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();
      final saved = await exportBinaryFile(
        filename: '${widget.exportFileBaseName}.png',
        bytes: bytes,
        mimeType: 'image/png',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imagem PNG salva: $saved')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível salvar o PNG: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = LayoutCalculator.calculate(widget.spec);
    final wCm = (layout.cardWidthMm / 10).toStringAsFixed(1).replaceAll('.', ',');
    final hCm = (layout.cardHeightMm / 10).toStringAsFixed(1).replaceAll('.', ',');

    return Dialog.fullscreen(
      backgroundColor: Colors.white,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.tinta,
          title: Text(
            widget.examTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: 'Salvar imagem PNG',
              onPressed: _saving ? null : _savePng,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_outlined),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: Container(
                  color: Colors.white,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(20),
                  child: RepaintBoundary(
                    key: _boundaryKey,
                    child: Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(8),
                      child: SheetLivePreview(
                        spec: widget.spec,
                        showOnlySingleCard: true,
                        cleanPrintMode: true,
                        schoolName: widget.schoolName,
                        examTitle: widget.examTitle,
                        className: widget.className,
                        subject: widget.subject,
                        qrPayloadRaw: widget.qrPayloadRaw,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: const BoxDecoration(
                color: AppColors.papel,
                border: Border(top: BorderSide(color: AppColors.borda)),
              ),
              child: Text(
                'Tire print desta tela ou toque em baixar para salvar em PNG ($wCm × $hCm cm).',
                textAlign: TextAlign.center,
                style: AppTheme.tabular(Theme.of(context).textTheme.bodySmall!),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
