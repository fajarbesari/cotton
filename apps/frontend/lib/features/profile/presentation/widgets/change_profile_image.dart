import 'dart:async';

import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/profile/presentation/widgets/avatar_change_content.dart';
import 'package:cotton/features/profile/providers/current_profile_image.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The large avatar on the profile screen with a "change photo" affordance.
///
/// Shares [currentProfileImageProvider] with the dashboard/topbar avatar so
/// every surface stays in sync. Tapping it opens [showAvatarChangeFlow].
class ChangeProfileImage extends ConsumerWidget {
  const ChangeProfileImage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final image = ref.watch(currentProfileImageProvider);
    final l10n = AppLocalizations.of(context);
    final p = CottonPalette.of(context);
    final label = l10n?.changeProfilePhoto ?? 'Change profile photo';

    return CottonTooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(9999),
          onTap: () => unawaited(showAvatarChangeFlow(context: context)),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              CottonAvatar(image: image, size: 96),
              Positioned(
                right: 0,
                bottom: 2,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: p.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.border, width: 1.5),
                  ),
                  child: Icon(
                    Icons.photo_camera_rounded,
                    size: 17,
                    color: p.primaryOnSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the avatar change picker, adaptive to the current window width:
///
/// * below 600dp (compact/mobile): a themed bottom sheet;
/// * at 600dp and above (tablet/desktop): a centered dialog pushed on the
///   local navigator (`useRootNavigator: false`, the same pattern as the
///   About/License dialogs) so it sits over the content area, not the
///   whole window.
///
/// Shows a success snackbar once the picker reports a completed change.
Future<void> showAvatarChangeFlow({required BuildContext context}) async {
  final l10n = AppLocalizations.of(context);
  final compact = CottonLayout.isCompact(MediaQuery.sizeOf(context).width);

  AvatarChangeResult? result;
  if (compact) {
    result = await showCottonModalBottomSheet<AvatarChangeResult>(
      context: context,
      builder: (context) => const AvatarChangeContent(
        presentation: AvatarChangePresentation.sheet,
      ),
    );
  } else {
    result = await showDialog<AvatarChangeResult>(
      context: context,
      useRootNavigator: false,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (context) => const _AvatarChangeDialog(),
    );
  }

  if (!context.mounted || result == null) return;

  final message = switch (result) {
    AvatarChangeResult.saved || AvatarChangeResult.presetSelected =>
      l10n?.avatarUpdated ?? 'Profile photo updated.',
    AvatarChangeResult.reset =>
      l10n?.avatarReset ?? 'Profile photo reset to default.',
  };
  showCottonSnackbar(context, message: message);
}

/// Centered dialog shell for >= 600dp, styled like [CottonDialog].
class _AvatarChangeDialog extends StatelessWidget {
  const _AvatarChangeDialog();

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Container(
          decoration: BoxDecoration(
            color: p.surfaceDim,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderSubtle),
            boxShadow: [
              BoxShadow(
                color: p.shadow,
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: const AvatarChangeContent(
            presentation: AvatarChangePresentation.dialog,
          ),
        ),
      ),
    );
  }
}
