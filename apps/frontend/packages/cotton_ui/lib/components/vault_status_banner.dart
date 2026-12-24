import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';

/// A security status banner showing vault encryption state with a pulse indicator.
class VaultStatusBanner extends StatefulWidget {
  /// Creates a [VaultStatusBanner].
  const VaultStatusBanner({
    super.key,
    this.title = 'Encrypted Vault Active',
    this.subtitle = 'AES-256-GCM protection enabled',
    this.isActive = true,
    this.icon = Icons.verified_user_rounded,
  });

  /// Main status title.
  final String title;

  /// Supporting status detail.
  final String subtitle;

  /// Whether the vault is active/secure.
  final bool isActive;

  /// Leading icon.
  final IconData icon;

  @override
  State<VaultStatusBanner> createState() => _VaultStatusBannerState();
}

class _VaultStatusBannerState extends State<VaultStatusBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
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
    final color = widget.isActive ? AppColors.success : AppColors.warning;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surfaceDim,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.28)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.10),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          SizedBox(
            width: 42,
            height: 42,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (widget.isActive)
                  FadeTransition(
                    opacity: Tween<double>(begin: 0.25, end: 0.8)
                        .animate(_controller),
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.9, end: 1.35)
                          .animate(_controller),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color.withValues(alpha: 0.18),
                        ),
                      ),
                    ),
                  ),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.14),
                    border: Border.all(color: color.withValues(alpha: 0.35)),
                  ),
                  child: Icon(widget.icon, color: color, size: 20),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.title,
                  style: AppTypography.titleMedium.copyWith(
                    fontSize: 15,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.subtitle,
                  style: AppTypography.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}
