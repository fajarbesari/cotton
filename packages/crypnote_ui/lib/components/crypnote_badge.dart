import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Predefined status styles for [CrypnoteBadge].
enum CrypnoteBadgeStatus {
  /// Positive / completed state.
  success,

  /// Waiting / in-progress state.
  pending,

  /// Encrypted / secured state.
  encrypted,

  /// Locked / protected state.
  locked,

  /// Unlocked / accessible state.
  unlocked,

  /// Failed / destructive state.
  error,

  /// Caution state.
  warning,

  /// Neutral informational state.
  neutral,
}

/// A small status chip/tag for labeling transactions and note states.
///
/// Uses a transparent tinted background with a matching text and border color.
class CrypnoteBadge extends StatelessWidget {
  /// Creates a [CrypnoteBadge] from a predefined [status].
  const CrypnoteBadge({
    super.key,
    required this.label,
    this.status = CrypnoteBadgeStatus.neutral,
    this.icon,
    this.color,
  });

  /// Text displayed inside the badge.
  final String label;

  /// The semantic status that determines the badge color.
  final CrypnoteBadgeStatus status;

  /// Optional leading icon.
  final IconData? icon;

  /// Optional color override. When provided, it takes precedence over [status].
  final Color? color;

  Color _resolveColor() {
    if (color != null) return color!;
    return switch (status) {
      CrypnoteBadgeStatus.success => AppColors.success,
      CrypnoteBadgeStatus.pending => AppColors.warning,
      CrypnoteBadgeStatus.encrypted => AppColors.primary,
      CrypnoteBadgeStatus.locked => AppColors.warning,
      CrypnoteBadgeStatus.unlocked => AppColors.success,
      CrypnoteBadgeStatus.error => AppColors.error,
      CrypnoteBadgeStatus.warning => AppColors.warning,
      CrypnoteBadgeStatus.neutral => AppColors.textSecondary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final resolved = _resolveColor();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: resolved.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: resolved.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: resolved),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: AppTypography.caption.copyWith(
              color: resolved,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}
