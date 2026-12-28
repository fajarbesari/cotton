import 'dart:async';
import 'dart:math' as math;

import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/features/profile/domain/sync_status.dart';
import 'package:cotton/features/profile/presentation/widgets/logout_dialog.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Runs a sync on request and shows its outcome in a [SyncStatusCard].
class SyncPreferences extends HookConsumerWidget {
  const SyncPreferences({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = useState<SyncStatus>(const SyncIdle());

    Future<void> sync() async {
      if (status.value is SyncRunning) return;
      status.value = const SyncRunning();
      SyncStatus outcome;
      try {
        outcome = SyncStatus.fromResult(
          await ref.read(cottonSyncServiceProvider).syncNowAuto(),
        );
      } catch (_) {
        outcome = const SyncFailed();
      }
      if (context.mounted) status.value = outcome;
    }

    return SyncStatusCard(
      status: status.value,
      onSync: () => unawaited(sync()),
      onSignIn: () => unawaited(_confirmSignIn(context)),
    );
  }
}

/// Signing in needs the login screen, which is only reachable signed out.
Future<void> _confirmSignIn(BuildContext context) {
  final l10n =
      AppLocalizations.of(context) ??
      lookupAppLocalizations(const Locale('en'));
  return showDialog<void>(
    context: context,
    useRootNavigator: false,
    builder: (_) => LogoutDialog(
      title: l10n.syncSignInDialogTitle,
      message: l10n.syncSignInDialogMessage,
      confirmLabel: l10n.syncSignIn,
    ),
  );
}

/// The sync section's card: status, action and privacy note.
///
/// Two independent adaptations:
/// * layout follows the width of the card itself, so it also fits the narrow
///   column of the two-column profile: stacked with a full-width button, or
///   one row with the button at the end;
/// * controls follow [ThemeData.platform], which in a browser is the system it
///   runs on: 48dp targets on touch systems, denser with a tooltip on desktop,
///   and the platform's own activity indicator.
class SyncStatusCard extends StatelessWidget {
  const SyncStatusCard({
    super.key,
    required this.status,
    required this.onSync,
    required this.onSignIn,
  });

  final SyncStatus status;
  final VoidCallback onSync;

  /// Called instead of [onSync] when only a new login can make sync work.
  final VoidCallback onSignIn;

  /// Narrowest content width with room for text and button side by side, at
  /// the default text size.
  static const double _inlineWidth = 420;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('en'));
    final look = _Look.of(status, l10n, p);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

    final summary = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: _StatusIcon(look)),
        const SizedBox(width: 12),
        Expanded(
          child: MergeSemantics(
            // Only outcomes of the user's own action are announced.
            child: Semantics(
              liveRegion: status is! SyncIdle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    look.title,
                    style: AppTypography.bodyMedium.copyWith(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  for (final line in look.lines)
                    Text(
                      line,
                      style: AppTypography.bodyMedium.copyWith(
                        color: p.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    return CottonCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inline = constraints.maxWidth >= _inlineWidth * textScale;
          final action = _SyncButton(
            label: switch (look.action) {
              _Action.sync => l10n.syncNow,
              _Action.retry => l10n.syncTryAgain,
              _Action.signIn => l10n.syncSignIn,
            },
            tooltip: look.action == _Action.signIn ? null : l10n.syncNowTooltip,
            onPressed: switch (status) {
              SyncRunning() => null,
              _ when look.action == _Action.signIn => onSignIn,
              _ => onSync,
            },
            expand: !inline,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (inline)
                Row(
                  children: [
                    Expanded(child: summary),
                    const SizedBox(width: 16),
                    action,
                  ],
                )
              else ...[
                summary,
                const SizedBox(height: 16),
                action,
              ],
              const SizedBox(height: 16),
              const CottonDivider(),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 16,
                      color: p.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.syncPrivacy,
                      style: AppTypography.caption.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// What the card's button does.
enum _Action { sync, retry, signIn }

/// Icon, colour, copy and action of one [SyncStatus].
class _Look {
  const _Look(
    this.title,
    this.lines, {
    this.icon,
    this.tone,
    this.action = _Action.sync,
  });

  factory _Look.of(
    SyncStatus status,
    AppLocalizations l10n,
    CottonPalette p,
  ) => switch (status) {
    SyncIdle() => _Look(l10n.syncIdleTitle, [
      l10n.syncIdleMessage,
    ], icon: Icons.sync_rounded),
    SyncRunning() => _Look(l10n.syncRunningTitle, [l10n.syncRunningMessage]),
    SyncDone(:final pushed, :final pulled, :final conflicts) => _Look(
      conflicts > 0 ? l10n.syncDoneConflictsTitle : l10n.syncDoneTitle,
      [
        if (pushed > 0 || pulled > 0)
          l10n.syncCounts(pushed, pulled)
        else if (conflicts == 0)
          l10n.syncNoChanges,
        if (conflicts > 0) l10n.syncConflicts(conflicts),
      ],
      icon: conflicts > 0 ? Icons.sync_problem_rounded : Icons.check_rounded,
      tone: conflicts > 0 ? AppColors.warning : AppColors.success,
    ),
    SyncSkipped(reason: SyncSkipReason.unspecified) => _Look(
      l10n.syncSkippedTitle,
      [l10n.syncSkippedMessage],
      icon: Icons.sync_disabled_rounded,
      tone: p.textSecondary,
      action: _Action.retry,
    ),
    SyncSkipped(reason: SyncSkipReason.signedOut) => _Look(
      l10n.syncSignedOutTitle,
      [l10n.syncSignedOutMessage],
      icon: Icons.cloud_off_rounded,
      tone: AppColors.warning,
      action: _Action.signIn,
    ),
    SyncSkipped(reason: SyncSkipReason.session) => _Look(
      l10n.syncSessionTitle,
      [l10n.syncSessionMessage],
      icon: Icons.cloud_off_rounded,
      tone: AppColors.warning,
      action: _Action.retry,
    ),
    // Trying again cannot help before the next login.
    SyncSkipped(reason: SyncSkipReason.key) => _Look(
      l10n.syncKeyTitle,
      [l10n.syncKeyMessage],
      icon: Icons.key_rounded,
      tone: AppColors.warning,
      action: _Action.signIn,
    ),
    SyncFailed() => _Look(
      l10n.syncFailedTitle,
      [l10n.syncFailedMessage],
      icon: Icons.priority_high_rounded,
      tone: AppColors.error,
      action: _Action.retry,
    ),
  };

  final String title;
  final List<String> lines;

  /// Null while a sync runs: an activity indicator takes its place.
  final IconData? icon;

  /// Fill of the icon tile; null for the quiet accent tint.
  final Color? tone;

  final _Action action;
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon(this.look);

  final _Look look;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final tone = look.tone;
    // The semantic colours are too light for a glyph on the light card, so
    // they fill the tile and the glyph takes the colour that contrasts.
    final glyph = tone == null
        ? p.primaryOnSurface
        : ThemeData.estimateBrightnessForColor(tone) == Brightness.dark
        ? Colors.white
        : AppColors.surface;
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.of(context).reduceMotion;

    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone ?? AppColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: look.icon == null && !still
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator.adaptive(
                strokeWidth: 2.4,
                valueColor: AlwaysStoppedAnimation(glyph),
                // On Apple platforms this is the colour of the ticks.
                backgroundColor: switch (Theme.of(context).platform) {
                  TargetPlatform.iOS || TargetPlatform.macOS => glyph,
                  _ => null,
                },
              ),
            )
          : Icon(
              look.icon ?? Icons.hourglass_top_rounded,
              size: 20,
              color: glyph,
            ),
    );
  }
}

/// [CottonButton] with platform sizing, a focus ring and button semantics.
class _SyncButton extends StatefulWidget {
  const _SyncButton({
    required this.label,
    required this.tooltip,
    required this.onPressed,
    required this.expand,
  });

  final String label;

  /// Shown on desktop only; null when the label says it all.
  final String? tooltip;
  final VoidCallback? onPressed;
  final bool expand;

  @override
  State<_SyncButton> createState() => _SyncButtonState();
}

class _SyncButtonState extends State<_SyncButton> {
  final _node = FocusNode(canRequestFocus: false, skipTraversal: true);
  var _focused = false;
  var _restoreFocus = false;

  @override
  void didUpdateWidget(_SyncButton old) {
    super.didUpdateWidget(old);
    // A disabled button loses focus. Give it back afterwards, so keyboard users
    // do not have to start from the top of the page.
    if (old.onPressed != null && widget.onPressed == null) {
      _restoreFocus = _focused;
    } else if (old.onPressed == null &&
        widget.onPressed != null &&
        _restoreFocus) {
      _restoreFocus = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final current = FocusManager.instance.primaryFocus;
        if (!mounted || (current != null && current is! FocusScopeNode)) return;
        _node.traversalDescendants.firstOrNull?.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => true,
      _ => false,
    };
    final showRing =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

    final button = MergeSemantics(
      child: Semantics(
        button: true,
        enabled: widget.onPressed != null,
        child: CottonButton(
          label: widget.label,
          onPressed: widget.onPressed,
          expand: widget.expand,
          height: math.max(
            touch ? 48 : 40,
            MediaQuery.textScalerOf(context).scale(20) + 12,
          ),
        ),
      ),
    );

    return Focus(
      focusNode: _node,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: showRing ? Border.all(color: p.textPrimary, width: 2) : null,
        ),
        child: switch (widget.tooltip) {
          final tooltip? when !touch => CottonTooltip(
            message: tooltip,
            child: button,
          ),
          _ => button,
        },
      ),
    );
  }
}
