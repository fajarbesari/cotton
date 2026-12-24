import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A custom Crypnote top app bar.
///
/// Displays a brand logo on the left, a centered page title, and optional
/// action widgets or a profile button on the right.
class CrypnoteTopBar extends StatelessWidget implements PreferredSizeWidget {
  /// Creates a [CrypnoteTopBar].
  const CrypnoteTopBar({
    super.key,
    this.title,
    this.logo,
    this.showLogo = true,
    this.actions,
    this.onProfileTap,
    this.profileAvatar,
    this.leading,
    this.centerTitle = true,
    this.backgroundColor = Colors.transparent,
    this.height = 64,
  });

  /// Page title displayed in the center.
  final String? title;

  /// Custom logo widget. Defaults to the built-in Crypnote mark.
  final Widget? logo;

  /// Whether to show the logo when no [leading] is provided.
  final bool showLogo;

  /// Action widgets displayed on the right.
  final List<Widget>? actions;

  /// Called when the default profile avatar button is tapped.
  /// Only used when [actions] is null.
  final VoidCallback? onProfileTap;

  /// Custom avatar widget for the profile button.
  final Widget? profileAvatar;

  /// Optional leading widget. Overrides the logo.
  final Widget? leading;

  /// Whether to center the title.
  final bool centerTitle;

  /// Background color.
  final Color backgroundColor;

  /// Toolbar height.
  final double height;

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final resolvedTitle = title;

    return AppBar(
      backgroundColor: backgroundColor,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: height,
      centerTitle: centerTitle,
      automaticallyImplyLeading: false,
      titleSpacing: 16,
      leadingWidth: leading != null || showLogo ? 72 : null,
      leading: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child:
              leading ?? (showLogo ? (logo ?? const CrypnoteLogoMark()) : null),
        ),
      ),
      title: resolvedTitle == null
          ? null
          : Text(
              resolvedTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.titleMedium.copyWith(
                color: p.textPrimary,
                fontSize: 18,
              ),
            ),
      actions: [
        ...?actions,
        if (actions == null)
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _ProfileButton(onTap: onProfileTap, avatar: profileAvatar),
          )
        else
          const SizedBox(width: 12),
      ],
    );
  }
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton({this.onTap, this.avatar});

  final VoidCallback? onTap;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Semantics(
      button: true,
      label: 'Open profile',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        splashColor: AppColors.primary.withValues(alpha: 0.10),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: p.surfaceDim,
            border: Border.all(color: p.borderSubtle, width: 1),
          ),
          child: Center(
            child: avatar ??
                const Icon(
                  Icons.person_outline_rounded,
                  color: AppColors.primary,
                  size: 22,
                ),
          ),
        ),
      ),
    );
  }
}

/// The default Crypnote brand mark used by [CrypnoteTopBar].
///
/// Renders a compact neon shield-lock icon with the brand gradient.
class CrypnoteLogoMark extends StatelessWidget {
  /// Creates a [CrypnoteLogoMark].
  const CrypnoteLogoMark(
      {super.key, this.size = 40, this.showWordmark = false});

  /// The size of the icon mark.
  final double size;

  /// Whether to show the "Crypnote" wordmark next to the icon.
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.18),
            AppColors.accentEmerald.withValues(alpha: 0.12),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: p.borderSubtle, width: 1),
      ),
      child: Center(
        child: ShaderMask(
          shaderCallback: (bounds) =>
              AppColors.primaryGradient.createShader(bounds),
          child: Icon(
            Icons.shield_rounded,
            size: size * 0.56,
            color: Colors.white,
          ),
        ),
      ),
    );

    if (!showWordmark) return mark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 10),
        Text(
          'Crypnote',
          style: AppTypography.titleMedium.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }
}
