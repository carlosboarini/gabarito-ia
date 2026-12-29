import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';

/// Badge de status que combina SEMPRE cor + ícone + texto (WCAG AA).
class StatusTag extends StatelessWidget {
  const StatusTag({
    super.key,
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
    this.compact = false,
  });

  final String label;
  final IconData icon;
  final Color foreground;
  final Color background;
  final bool compact;

  factory StatusTag.ok(String label, {bool compact = false}) => StatusTag(
        label: label,
        icon: Icons.check_circle_outline_rounded,
        foreground: AppColors.verdeAcerto,
        background: AppColors.verdeFundo,
        compact: compact,
      );

  factory StatusTag.warning(String label, {bool compact = false}) => StatusTag(
        label: label,
        icon: Icons.warning_amber_rounded,
        foreground: AppColors.ambarAtencao,
        background: AppColors.ambarFundo,
        compact: compact,
      );

  factory StatusTag.error(String label, {bool compact = false}) => StatusTag(
        label: label,
        icon: Icons.error_outline_rounded,
        foreground: AppColors.vermelhoErro,
        background: AppColors.vermelhoFundo,
        compact: compact,
      );

  factory StatusTag.info(String label, {bool compact = false}) => StatusTag(
        label: label,
        icon: Icons.description_outlined,
        foreground: AppColors.azulBic,
        background: AppColors.azulBicFundo,
        compact: compact,
      );

  factory StatusTag.neutral(String label, {bool compact = false}) => StatusTag(
        label: label,
        icon: Icons.schedule_rounded,
        foreground: AppColors.grafite,
        background: AppColors.prancheta,
        compact: compact,
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: foreground.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 13 : 14, color: foreground),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                    fontSize: compact ? 11.5 : 12,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fundo de prancheta com malha pontilhada sutil (16 px) para destacar a `FolhaViva`.
class PranchetaBackground extends StatelessWidget {
  const PranchetaBackground({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _DotGridPainter(),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  const _DotGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.prancheta,
    );
    final dotPaint = Paint()..color = AppColors.bordaForte.withValues(alpha: 0.55);
    const step = 16.0;
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
