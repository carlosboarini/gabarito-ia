import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/models/classroom_models.dart';
import '../../../../core/models/template_spec.dart';
import '../../../templates/domain/layout_calculator.dart';

/// Exibe a foto JPEG retificada do cartão com overlay colorido exato
/// sobre as coordenadas normalizadas das bolhas (`US-12`).
class RectifiedScanOverlay extends StatelessWidget {
  const RectifiedScanOverlay({
    super.key,
    required this.imageBytes,
    required this.spec,
    required this.answers,
    required this.answerKey,
  });

  final Uint8List imageBytes;
  final TemplateSpec spec;
  final Map<int, QuestionReadResult> answers;
  final Map<int, AnswerKeyItem> answerKey;

  @override
  Widget build(BuildContext context) {
    final layout =
        spec.computedLayout ?? LayoutCalculator.calculate(spec).computedLayout;
    final aspect = layout.fiducialBoxWidthMm / layout.fiducialBoxHeightMm;

    return AspectRatio(
      aspectRatio: aspect,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.folha,
          borderRadius: BorderRadius.circular(2),
          border: Border.all(color: AppColors.bordaForte, width: 1),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(
                imageBytes,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.medium,
              ),
              CustomPaint(
                painter: _RectifiedOverlayPainter(
                  layout: layout,
                  answers: answers,
                  answerKey: answerKey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RectifiedOverlayPainter extends CustomPainter {
  const _RectifiedOverlayPainter({
    required this.layout,
    required this.answers,
    required this.answerKey,
  });

  final ComputedLayout layout;
  final Map<int, QuestionReadResult> answers;
  final Map<int, AnswerKeyItem> answerKey;

  @override
  void paint(Canvas canvas, Size size) {
    for (final group in layout.bubbles) {
      if (group.kind != 'question' || group.questionNumber == null) continue;
      final qNum = group.questionNumber!;
      final read = answers[qNum];
      final key = answerKey[qNum];
      final correctSet = key?.correctOptions.toSet() ?? const <String>{};
      final isAnnulled = key?.isAnnulled ?? false;

      for (final b in group.bubbles) {
        final center = Offset(b.cx * size.width, b.cy * size.height);
        final radius = b.r * size.width * 1.15;
        final isSelected = read?.selected.contains(b.value) ?? false;
        final isCorrectOpt = !isAnnulled && correctSet.contains(b.value);

        Color? fill;
        Color? stroke;
        double strokeWidth = 2.0;

        if (isSelected) {
          if (read!.state == BubbleReadState.multiple ||
              read.state == BubbleReadState.ambiguous) {
            stroke = AppColors.ambarAtencao;
            fill = AppColors.ambarAtencao.withValues(alpha: 0.28);
          } else if (isAnnulled) {
            stroke = AppColors.ambarAtencao;
            fill = AppColors.ambarAtencao.withValues(alpha: 0.22);
          } else if (correctSet.contains(b.value)) {
            stroke = AppColors.verdeAcerto;
            fill = AppColors.verdeAcerto.withValues(alpha: 0.30);
          } else {
            stroke = AppColors.vermelhoErro;
            fill = AppColors.vermelhoErro.withValues(alpha: 0.30);
          }
        } else if (isCorrectOpt) {
          // Destaca o gabarito oficial quando o aluno errou ou deixou em branco.
          final missed = read == null ||
              read.state == BubbleReadState.blank ||
              read.selected.isEmpty ||
              !correctSet.contains(read.selected.first);
          if (missed) {
            stroke = AppColors.ambarAtencao;
            fill = AppColors.ambarAtencao.withValues(alpha: 0.14);
            strokeWidth = 1.8;
          }
        }

        if (fill != null) {
          canvas.drawCircle(center, radius, Paint()..color = fill);
        }
        if (stroke != null) {
          canvas.drawCircle(
            center,
            radius,
            Paint()
              ..color = stroke
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeWidth,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RectifiedOverlayPainter oldDelegate) =>
      oldDelegate.answers != answers ||
      oldDelegate.answerKey != answerKey ||
      oldDelegate.layout != layout;
}
