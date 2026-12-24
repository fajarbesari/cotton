import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';
import 'crypnote_button.dart';
import 'crypnote_text_field.dart';

/// Shows a themed Crypnote modal bottom sheet.
Future<T?> showCrypnoteModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  final p = CrypnotePalette.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(
            color: p.surfaceDim,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: p.borderSubtle),
            boxShadow: [
              BoxShadow(
                color: p.shadow,
                blurRadius: 24,
                offset: const Offset(0, -8),
              ),
            ],
          ),
          child: SafeArea(top: false, child: builder(ctx)),
        ),
      );
    },
  );
}

/// A ready-made PIN / security confirmation sheet content.
class CrypnotePinSheet extends StatefulWidget {
  /// Creates a [CrypnotePinSheet].
  const CrypnotePinSheet({
    super.key,
    this.title = 'Decrypt Note',
    this.message = 'Enter your vault PIN to decrypt this note.',
    this.confirmLabel = 'Decrypt',
    this.onBiometric,
  });

  /// Sheet title.
  final String title;

  /// Message shown below title.
  final String message;

  /// Confirm button label.
  final String confirmLabel;

  /// Optional biometric callback. When null, biometric button is hidden.
  final VoidCallback? onBiometric;

  @override
  State<CrypnotePinSheet> createState() => _CrypnotePinSheetState();
}

class _CrypnotePinSheetState extends State<CrypnotePinSheet> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.trim().length < 4) {
      setState(() => _error = 'PIN must be at least 4 digits.');
      return;
    }
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.lock_open_rounded,
                    color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.title,
                  style:
                      AppTypography.titleMedium.copyWith(color: p.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            widget.message,
            style: AppTypography.bodyMedium.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: 16),
          CrypnoteTextField(
            controller: _controller,
            label: 'Vault PIN',
            hintText: 'Enter PIN',
            prefixIcon: Icons.pin_outlined,
            obscureText: true,
            enablePasswordToggle: true,
            keyboardType: TextInputType.number,
            errorText: _error,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 16),
          CrypnoteButton(
            label: widget.confirmLabel,
            expand: true,
            icon: Icons.shield_rounded,
            onPressed: _submit,
          ),
          if (widget.onBiometric != null) ...[
            const SizedBox(height: 10),
            CrypnoteButton(
              label: 'Use Biometric',
              variant: CrypnoteButtonVariant.secondary,
              expand: true,
              icon: Icons.fingerprint_rounded,
              onPressed: () {
                widget.onBiometric?.call();
                Navigator.of(context).pop('biometric');
              },
            ),
          ],
        ],
      ),
    );
  }
}
