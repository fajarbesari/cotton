import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// Shows a themed snackbar.
void showCrypnoteSnackbar(
  BuildContext context, {
  required String message,
  String? actionLabel,
  VoidCallback? onAction,
  bool error = false,
}) {
  final p = CrypnotePalette.of(context);
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      backgroundColor: p.surfaceDim,
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
            color: (error ? AppColors.error : AppColors.primary)
                .withValues(alpha: 0.35)),
      ),
      content: Text(message,
          style: AppTypography.bodyMedium
              .copyWith(color: p.textPrimary, fontSize: 13)),
      action: actionLabel == null
          ? null
          : SnackBarAction(
              label: actionLabel,
              textColor: AppColors.primary,
              onPressed: onAction ?? () {}),
    ),
  );
}
