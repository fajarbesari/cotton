import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';
import 'crypnote_badge.dart';
import 'crypnote_button.dart';

/// A summary card for an encrypted note with lock/decrypt interactions.
class SecureNoteCard extends StatelessWidget {
  /// Creates a [SecureNoteCard].
  const SecureNoteCard({
    super.key,
    required this.title,
    required this.snippet,
    required this.dateLabel,
    this.onTap,
    this.onAction,
    this.isEncrypted = true,
    this.isLocked = true,
    this.encryptionLabel = 'Encrypted',
    this.actionLabel,
    this.maxSnippetLines = 2,
    this.trailing,
  });

  /// Note title.
  final String title;

  /// Short preview of the note content (ciphertext or decrypted text).
  final String snippet;

  /// Human-readable last updated label.
  final String dateLabel;

  /// Called when the card is tapped.
  final VoidCallback? onTap;

  /// Called when the action button is pressed.
  final VoidCallback? onAction;

  /// Whether to show the encryption indicator.
  final bool isEncrypted;

  /// Whether the note is currently locked.
  final bool isLocked;

  /// Label shown in the encryption badge.
  final String encryptionLabel;

  /// Action button label. Defaults to "Decrypt" when locked, "View Full" when unlocked.
  final String? actionLabel;

  /// Maximum lines for the snippet preview.
  final int maxSnippetLines;

  /// Optional trailing widget placed in the header row.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final radius = BorderRadius.circular(16);
    final statusColor = isLocked ? AppColors.warning : AppColors.success;
    final resolvedAction = actionLabel ?? (isLocked ? 'Decrypt' : 'View Full');

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surfaceDim,
        borderRadius: radius,
        border: Border.all(color: p.borderSubtle, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          splashColor: AppColors.primary.withValues(alpha: 0.06),
          highlightColor: AppColors.primary.withValues(alpha: 0.04),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: statusColor.withValues(alpha: 0.22)),
                      ),
                      child: Icon(
                        isLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
                        color: statusColor,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.titleMedium.copyWith(
                              fontSize: 16,
                              color: p.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            dateLabel,
                            style: AppTypography.caption
                                .copyWith(color: p.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 8),
                      trailing!,
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Text(
                    snippet,
                    key: ValueKey<String>(snippet),
                    maxLines: maxSnippetLines,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium.copyWith(
                      color: p.textSecondary,
                      height: 1.55,
                      fontFamily: isLocked ? 'monospace' : null,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (isEncrypted)
                      CrypnoteBadge(
                        label: isLocked ? encryptionLabel : 'Unlocked',
                        status: isLocked
                            ? CrypnoteBadgeStatus.encrypted
                            : CrypnoteBadgeStatus.success,
                        icon: isLocked
                            ? Icons.lock_rounded
                            : Icons.verified_rounded,
                      ),
                    const Spacer(),
                    SizedBox(
                      height: 36,
                      child: CrypnoteButton(
                        label: resolvedAction,
                        variant: isLocked
                            ? CrypnoteButtonVariant.secondary
                            : CrypnoteButtonVariant.primary,
                        height: 36,
                        borderRadius: 10,
                        onPressed: onAction ?? onTap,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
