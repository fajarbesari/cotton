import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A simple drag-and-drop style file picker zone for web.
class CrypnoteFileDropZone extends StatelessWidget {
  /// Creates a [CrypnoteFileDropZone].
  const CrypnoteFileDropZone({
    super.key,
    required this.onPick,
    this.title = 'Drop backup file here',
    this.subtitle = 'or click to choose a file',
    this.icon = Icons.cloud_upload_outlined,
  });

  final VoidCallback onPick;
  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        decoration: BoxDecoration(
          color: p.surfaceDim,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.25), width: 1.2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.primary, size: 34),
            const SizedBox(height: 12),
            Text(title,
                style: AppTypography.titleMedium
                    .copyWith(color: p.textPrimary, fontSize: 16)),
            const SizedBox(height: 4),
            Text(subtitle,
                style:
                    AppTypography.bodyMedium.copyWith(color: p.textSecondary)),
          ],
        ),
      ),
    );
  }
}
