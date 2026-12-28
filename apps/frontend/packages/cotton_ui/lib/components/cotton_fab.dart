import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/cotton_palette.dart';

/// A floating action button with Cotton neon glow/pulse effect.
class CottonFloatingActionButton extends StatefulWidget {
  /// Creates a [CottonFloatingActionButton].
  const CottonFloatingActionButton({
    super.key,
    required this.onPressed,
    this.icon = Icons.add_rounded,
    this.tooltip,
    this.pulse = true,
    this.size = 60,
  });

  /// Tap callback.
  final VoidCallback? onPressed;

  /// Icon displayed inside the button.
  final IconData icon;

  /// Tooltip text.
  final String? tooltip;

  /// Whether to show the pulse/glow animation.
  final bool pulse;

  /// Button size.
  final double size;

  @override
  State<CottonFloatingActionButton> createState() =>
      _CottonFloatingActionButtonState();
}

class _CottonFloatingActionButtonState
    extends State<CottonFloatingActionButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final button = SizedBox(
      width: widget.size,
      height: widget.size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: p.gradient,
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: isDark ? 0.35 : 0.22),
              blurRadius: 22,
              spreadRadius: 1,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onPressed,
            child: Icon(
              widget.icon,
              color: isDark ? AppColors.surface : Colors.white,
              size: 28,
            ),
          ),
        ),
      ),
    );

    final child = widget.pulse
        ? Stack(
            alignment: Alignment.center,
            children: [
              ScaleTransition(
                scale: Tween<double>(begin: 1.0, end: 1.25).animate(
                  CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
                ),
                child: FadeTransition(
                  opacity:
                      Tween<double>(begin: 0.22, end: 0.0).animate(_controller),
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                ),
              ),
              button,
            ],
          )
        : button;

    return Semantics(
      container: true,
      button: true,
      enabled: widget.onPressed != null,
      child: widget.tooltip == null
          ? child
          : Tooltip(message: widget.tooltip!, child: child),
    );
  }
}
