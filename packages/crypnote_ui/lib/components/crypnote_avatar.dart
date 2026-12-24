import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A themed avatar.
class CrypnoteAvatar extends StatelessWidget {
  /// Creates a [CrypnoteAvatar].
  const CrypnoteAvatar({
    super.key,
    this.image,
    this.initials,
    this.size = 40,
    this.icon = Icons.person_rounded,
  });

  final ImageProvider? image;
  final String? initials;
  final double size;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary.withValues(alpha: 0.12),
        border: Border.all(color: p.borderSubtle),
        image: image != null
            ? DecorationImage(image: image!, fit: BoxFit.cover)
            : null,
      ),
      child: image != null
          ? null
          : Center(
              child: initials != null && initials!.isNotEmpty
                  ? Text(
                      initials!.toUpperCase(),
                      style: AppTypography.caption.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700),
                    )
                  : Icon(icon, color: AppColors.primary, size: size * 0.5),
            ),
    );
  }
}
