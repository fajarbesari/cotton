import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';

/// Toast variants for [CottonInteractiveToast].
enum CottonToastType { success, error, warning, info }

/// A floating themed toast notification.
class CottonInteractiveToast extends StatelessWidget {
  /// Creates a [CottonInteractiveToast].
  const CottonInteractiveToast({
    super.key,
    required this.message,
    this.title,
    this.type = CottonToastType.info,
    this.icon,
    this.onClose,
  });

  /// Main message.
  final String message;

  /// Optional title.
  final String? title;

  /// Visual type.
  final CottonToastType type;

  /// Optional icon override.
  final IconData? icon;

  /// Close callback.
  final VoidCallback? onClose;

  Color _color() {
    switch (type) {
      case CottonToastType.success:
        return AppColors.success;
      case CottonToastType.error:
        return AppColors.error;
      case CottonToastType.warning:
        return AppColors.warning;
      case CottonToastType.info:
        return AppColors.primary;
    }
  }

  IconData _icon() {
    if (icon != null) return icon!;
    switch (type) {
      case CottonToastType.success:
        return Icons.check_circle_rounded;
      case CottonToastType.error:
        return Icons.error_rounded;
      case CottonToastType.warning:
        return Icons.warning_amber_rounded;
      case CottonToastType.info:
        return Icons.info_rounded;
    }
  }

  /// Shows a floating toast overlay.
  static void show(
    BuildContext context, {
    required String message,
    String? title,
    CottonToastType type = CottonToastType.info,
    Duration duration = const Duration(seconds: 2),
  }) {
    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => _ToastOverlay(
        message: message,
        title: title,
        type: type,
        duration: duration,
        onDismiss: () => entry.remove(),
      ),
    );
    overlay.insert(entry);
  }

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final color = _color();
    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: p.surfaceDim,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
          boxShadow: [
            BoxShadow(
              color: p.shadow,
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_icon(), color: color, size: 20),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(
                      title!,
                      style: AppTypography.caption.copyWith(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  Text(
                    message,
                    style: AppTypography.bodyMedium.copyWith(
                      color: p.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            if (onClose != null) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onClose,
                child:
                    Icon(Icons.close_rounded, size: 18, color: p.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ToastOverlay extends StatefulWidget {
  const _ToastOverlay({
    required this.message,
    required this.type,
    required this.duration,
    required this.onDismiss,
    this.title,
  });

  final String message;
  final String? title;
  final CottonToastType type;
  final Duration duration;
  final VoidCallback onDismiss;

  @override
  State<_ToastOverlay> createState() => _ToastOverlayState();
}

class _ToastOverlayState extends State<_ToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _offset;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _offset = Tween(begin: const Offset(0, -0.4), end: Offset.zero).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _opacity = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _controller.forward();
    Timer(widget.duration, () async {
      if (!mounted) return;
      await _controller.reverse();
      widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 16,
      left: 0,
      right: 0,
      child: SlideTransition(
        position: _offset,
        child: FadeTransition(
          opacity: _opacity,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: CottonInteractiveToast(
                message: widget.message,
                title: widget.title,
                type: widget.type,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
