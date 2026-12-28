import 'dart:async';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/features/profile/domain/avatar_path_image_provider_stub.dart'
    if (dart.library.io) 'package:cotton/features/profile/domain/avatar_path_image_provider_io.dart'
    as avatar_path_image;
import 'package:cotton/features/profile/domain/avatar_picker.dart';
import 'package:cotton/features/profile/domain/avatar_pick_registry.dart';
import 'package:cotton/features/profile/presentation/widgets/image_grid_selector.dart';
import 'package:cotton/features/profile/providers/current_profile_image.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// How the avatar change picker is presented.
enum AvatarChangePresentation {
  /// Bottom sheet, used below the compact breakpoint (600dp).
  sheet,

  /// Centered dialog on the local navigator, used at >= 600dp so it stays
  /// aligned with the content area next to the sidebar.
  dialog,
}

/// Result handed back when the picker closes after a successful change.
enum AvatarChangeResult {
  /// A picked file was saved as the new avatar.
  saved,

  /// One of the built-in presets was applied.
  presetSelected,

  /// The avatar was reset to the default preset.
  reset,
}

/// Which avatar sources the current platform supports.
///
/// Unsupported sources are hidden instead of shown disabled, so the picker
/// never offers an action the platform cannot fulfil. The mapping mirrors the
/// [AvatarPicker] service: the camera only exists on Android/iOS, while the
/// gallery and the file dialog are available on every platform (on mobile
/// [AvatarPicker.pickFromFile] delegates to the gallery).
@immutable
class AvatarSourceCapabilities {
  const AvatarSourceCapabilities({
    required this.camera,
    required this.gallery,
    required this.file,
  });

  final bool camera;
  final bool gallery;
  final bool file;

  /// Capabilities of the platform currently running the app.
  factory AvatarSourceCapabilities.current() {
    final camera =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return AvatarSourceCapabilities(camera: camera, gallery: true, file: true);
  }
}

enum _AvatarChangeView { sources, presets, preview }

/// Body of the avatar change picker: choose a source, review a preset grid,
/// or preview and confirm a picked file before it is saved.
class AvatarChangeContent extends ConsumerStatefulWidget {
  const AvatarChangeContent({
    super.key,
    this.presentation = AvatarChangePresentation.sheet,
  });

  /// Visual treatment (drag handle + padding) of the host route.
  final AvatarChangePresentation presentation;

  @override
  ConsumerState<AvatarChangeContent> createState() =>
      _AvatarChangeContentState();
}

class _AvatarChangeContentState extends ConsumerState<AvatarChangeContent> {
  var _view = _AvatarChangeView.sources;
  var _operating = false;
  var _saving = false;
  var _resetting = false;
  String? _pickedPath;
  Uint8List? _previewBytes;
  String? _error;

  bool get _busy => _operating || _saving || _resetting;

  AppLocalizations? get _l10n => AppLocalizations.of(context);

  @override
  void dispose() {
    // Drop any still-pending in-memory pick so cancelling (or dismissing)
    // the preview never leaks registry bytes.
    _discardPicked();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _pick(Future<String?> Function() run) async {
    if (_busy) return;
    _operating = true;
    setState(() => _error = null);
    try {
      final sourcePath = await run();
      if (!mounted) return;
      if (sourcePath == null || sourcePath.isEmpty) {
        // Cancelled (or unsupported on this platform): stay quiet.
        return;
      }
      _enterPreview(sourcePath);
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = _messageFor(
          error,
          fallback:
              _l10n?.avatarPickFailed ??
              "Couldn't open the image picker. Try again.",
        ),
      );
    } finally {
      if (mounted) setState(() => _operating = false);
    }
  }

  /// Moves into the preview view for a picked source.
  ///
  /// On platforms without real file paths the picker hands back a registry
  /// id whose bytes live in memory ([AvatarPickRegistry]); borrow them for
  /// the preview and re-register immediately so the save step can still
  /// consume them.
  void _enterPreview(String sourcePath) {
    var path = sourcePath;
    Uint8List? previewBytes;
    final pending = AvatarPickRegistry.take(path);
    if (pending != null) {
      previewBytes = pending;
      path = AvatarPickRegistry.put(pending);
    }
    setState(() {
      _pickedPath = path;
      _previewBytes = previewBytes;
      _error = null;
      _view = _AvatarChangeView.preview;
    });
  }

  Future<void> _save() async {
    final path = _pickedPath;
    if (path == null || _busy) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(currentProfileImageProvider.notifier)
          .setFromPickedFile(path);
      if (!mounted) return;
      Navigator.of(context).pop(AvatarChangeResult.saved);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _messageFor(
          error,
          fallback:
              _l10n?.avatarUpdateFailed ??
              "Couldn't update profile photo. Try again.",
        );
      });
    }
  }

  Future<void> _applyPreset(ImageProvider preset) async {
    if (_busy || preset is! AssetImage) return;
    _operating = true;
    setState(() => _error = null);
    try {
      await ref
          .read(currentProfileImageProvider.notifier)
          .setFromPreset(preset.assetName);
      if (!mounted) return;
      Navigator.of(context).pop(AvatarChangeResult.presetSelected);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _operating = false;
        _error = _messageFor(
          error,
          fallback:
              _l10n?.avatarUpdateFailed ??
              "Couldn't update profile photo. Try again.",
        );
      });
    }
  }

  Future<void> _reset() async {
    if (_busy) return;
    setState(() {
      _resetting = true;
      _error = null;
    });
    try {
      await ref.read(currentProfileImageProvider.notifier).resetToDefault();
      if (!mounted) return;
      Navigator.of(context).pop(AvatarChangeResult.reset);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _resetting = false;
        _error = _messageFor(
          error,
          fallback:
              _l10n?.avatarUpdateFailed ??
              "Couldn't update profile photo. Try again.",
        );
      });
    }
  }

  void _backFromSubview() {
    if (_busy) return;
    setState(() {
      _view = _AvatarChangeView.sources;
      _error = null;
      _discardPicked();
    });
  }

  void _discardPicked() {
    final path = _pickedPath;
    if (path != null && _previewBytes != null) {
      // Registry-backed pick: remove the pending bytes from memory.
      AvatarPickRegistry.take(path);
    }
    _pickedPath = null;
    _previewBytes = null;
  }

  /// Maps platform/service failures onto user-facing copy. Best effort:
  /// the picker itself returns `null` for cancel/unsupported, so this only
  /// covers failures thrown while saving.
  String _messageFor(Object error, {required String fallback}) {
    final l10n = _l10n;
    final text = (error is CottonException ? error.message : error.toString())
        .toLowerCase();
    if (error is PlatformException) {
      final code = error.code.toLowerCase();
      if (code.contains('access_denied') ||
          code.contains('permission') ||
          text.contains('permission')) {
        return l10n?.avatarErrorPermission ??
            'Access denied. Allow photo access in your settings to continue.';
      }
      if (code.contains('invalid') ||
          code.contains('unsupported') ||
          code.contains('format') ||
          text.contains('unsupported') ||
          text.contains('format')) {
        return l10n?.avatarErrorUnsupported ??
            "This file type isn't supported. Choose a JPG, PNG, or WebP image.";
      }
    }
    if (text.contains('readable image') ||
        text.contains('not a ') ||
        text.contains('unsupported') ||
        text.contains('empty')) {
      return l10n?.avatarErrorUnsupported ??
          "This file type isn't supported. Choose a JPG, PNG, or WebP image.";
    }
    if (text.contains('too large') ||
        text.contains('too big') ||
        text.contains('size limit')) {
      return l10n?.avatarErrorTooLarge ??
          'This image is too large. Choose a smaller one.';
    }
    return fallback;
  }

  // ---------------------------------------------------------------------------
  // Views
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        widget.presentation == AvatarChangePresentation.sheet ? 8 : 16,
        20,
        20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 4),
            // Errors are shown inline (a SnackBar would render behind the
            // sheet/dialog route) in a Cotton-styled alert.
            if (_error != null) ...[
              CottonInlineAlert(
                type: CottonInlineAlertType.error,
                message: _error!,
              ),
              const SizedBox(height: 12),
            ],
            switch (_view) {
              _AvatarChangeView.sources => _buildSources(),
              _AvatarChangeView.presets => _buildPresets(),
              _AvatarChangeView.preview => _buildPreview(),
            },
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final p = CottonPalette.of(context);
    final l10n = _l10n;
    final title = switch (_view) {
      _AvatarChangeView.sources =>
        l10n?.changeProfilePhoto ?? 'Change profile photo',
      _AvatarChangeView.presets => l10n?.choosePreset ?? 'Choose a preset',
      _AvatarChangeView.preview => l10n?.avatarPreviewTitle ?? 'Preview',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.presentation == AvatarChangePresentation.sheet) ...[
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: p.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            if (_view != _AvatarChangeView.sources)
              IconButton(
                onPressed: _busy ? null : _backFromSubview,
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              ),
            Expanded(
              child: Text(
                title,
                style: AppTypography.titleMedium.copyWith(color: p.textPrimary),
              ),
            ),
            IconButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
              tooltip: l10n?.close ?? 'Close',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSources() {
    final p = CottonPalette.of(context);
    final l10n = _l10n;
    final caps = AvatarSourceCapabilities.current();
    final isCustom = ref.read(currentProfileImageProvider.notifier).isCustom;

    final sourceTiles = <Widget>[
      if (caps.camera)
        _SourceTile(
          icon: Icons.photo_camera_rounded,
          title: l10n?.takePhoto ?? 'Take a photo',
          onTap: () => unawaited(_pick(() => AvatarPicker().pickFromCamera())),
        ),
      if (caps.gallery)
        _SourceTile(
          icon: Icons.image_rounded,
          title: l10n?.chooseFromGallery ?? 'Choose from gallery',
          onTap: () => unawaited(_pick(() => AvatarPicker().pickFromGallery())),
        ),
      if (caps.file)
        _SourceTile(
          icon: Icons.folder_open_rounded,
          title: l10n?.chooseFile ?? 'Choose a file',
          onTap: () => unawaited(_pick(() => AvatarPicker().pickFromFile())),
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (sourceTiles.isNotEmpty) ...[
          ...sourceTiles,
          const SizedBox(height: 12),
          Divider(color: p.borderSubtle, height: 1),
          const SizedBox(height: 12),
        ],
        _SourceTile(
          icon: Icons.grid_view_rounded,
          title: l10n?.choosePreset ?? 'Choose a preset',
          onTap: _busy
              ? null
              : () => setState(() => _view = _AvatarChangeView.presets),
        ),
        if (isCustom) ...[
          _SourceTile(
            icon: Icons.restart_alt_rounded,
            title: l10n?.resetAvatar ?? 'Reset to default',
            trailing: _resetting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            onTap: _resetting ? null : () => unawaited(_reset()),
          ),
        ],
      ],
    );
  }

  Widget _buildPresets() {
    final notifier = ref.read(currentProfileImageProvider.notifier);
    final current = ref.watch(currentProfileImageProvider);
    return ImageGridSelector(
      items: notifier.presets,
      initialItem: current,
      onSelected: (item) => unawaited(_applyPreset(item)),
    );
  }

  Widget _buildPreview() {
    final p = CottonPalette.of(context);
    final l10n = _l10n;
    if (_pickedPath == null) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: ClipOval(
            child: SizedBox(width: 152, height: 152, child: _previewImage()),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          l10n?.avatarPreviewHint ?? 'This is how your avatar will look.',
          textAlign: TextAlign.center,
          style: AppTypography.bodyMedium.copyWith(color: p.textSecondary),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: CottonButton(
                label: l10n?.cancel ?? 'Cancel',
                variant: CottonButtonVariant.secondary,
                onPressed: _saving ? null : _backFromSubview,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CottonButton(
                label: l10n?.saveAvatar ?? 'Save',
                isLoading: _saving,
                onPressed: _saving ? null : () => unawaited(_save()),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _previewImage() {
    final bytes = _previewBytes;
    final path = _pickedPath;
    final ImageProvider? provider;
    if (bytes != null) {
      provider = MemoryImage(bytes);
    } else if (path != null) {
      // Native: real file path. Web: path-less picks are always registry-backed
      // (bytes branch above); a non-registry path has no safe local loader.
      provider = avatar_path_image.fileImageProviderFromPath(path);
    } else {
      provider = null;
    }

    if (provider == null) {
      return _previewFallback();
    }
    return Image(
      image: provider,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => _previewFallback(),
    );
  }

  Widget _previewFallback() {
    final p = CottonPalette.of(context);
    return Container(
      color: AppColors.primary.withValues(alpha: 0.12),
      alignment: Alignment.center,
      child: Icon(
        Icons.broken_image_rounded,
        color: p.primaryOnSurface,
        size: 44,
      ),
    );
  }
}

/// One tappable source row with a leading icon and an optional trailing
/// widget (e.g. a spinner while an action runs).
class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: CottonSettingsTile(
        title: title,
        onTap: onTap,
        trailing: trailing,
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: p.primaryOnSurface, size: 20),
        ),
      ),
    );
  }
}
