import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';

/// A branded Cotton text input field.
///
/// Features a themed surface background, subtle default border, and a neon cyan
/// focus border. Supports optional prefix/suffix icons and a built-in password
/// visibility toggle.
class CottonTextField extends StatefulWidget {
  /// Creates a [CottonTextField].
  const CottonTextField({
    super.key,
    this.controller,
    this.initialValue,
    this.label,
    this.hintText,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.enablePasswordToggle = false,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.autovalidateMode,
    this.enabled = true,
    this.readOnly = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.inputFormatters,
    this.focusNode,
    this.autofocus = false,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
  });

  /// Controls the text being edited.
  final TextEditingController? controller;

  /// Initial value when no [controller] is provided.
  final String? initialValue;

  /// Optional label displayed above the field.
  final String? label;

  /// Placeholder text shown inside the field.
  final String? hintText;

  /// Helper text displayed below the field.
  final String? helperText;

  /// Error text displayed below the field.
  final String? errorText;

  /// Optional leading icon.
  final IconData? prefixIcon;

  /// Optional trailing icon. Ignored when [enablePasswordToggle] is true.
  final IconData? suffixIcon;

  /// Whether to obscure the text (password mode).
  final bool obscureText;

  /// Shows a visibility toggle button when true.
  final bool enablePasswordToggle;

  /// Keyboard type.
  final TextInputType? keyboardType;

  /// Action button for the keyboard.
  final TextInputAction? textInputAction;

  /// Called when the text changes.
  final ValueChanged<String>? onChanged;

  /// Called when the user submits.
  final ValueChanged<String>? onSubmitted;

  /// Validator for form integration.
  final FormFieldValidator<String>? validator;

  /// When [validator] runs by itself. By default only a form runs it.
  final AutovalidateMode? autovalidateMode;

  /// Whether the field is interactive.
  final bool enabled;

  /// Whether the field is read-only.
  final bool readOnly;

  /// Maximum number of lines.
  final int maxLines;

  /// Minimum number of lines.
  final int? minLines;

  /// Maximum character length.
  final int? maxLength;

  /// Input formatters.
  final List<TextInputFormatter>? inputFormatters;

  /// External focus node.
  final FocusNode? focusNode;

  /// Whether to autofocus on build.
  final bool autofocus;

  /// Text capitalization behavior.
  final TextCapitalization textCapitalization;

  /// What browsers and password managers may fill in, see [AutofillHints].
  final Iterable<String>? autofillHints;

  @override
  State<CottonTextField> createState() => _CottonTextFieldState();
}

class _CottonTextFieldState extends State<CottonTextField> {
  late bool _obscured;

  @override
  void initState() {
    super.initState();
    _obscured = widget.obscureText;
  }

  @override
  void didUpdateWidget(covariant CottonTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.obscureText != widget.obscureText) {
      _obscured = widget.obscureText;
    }
  }

  OutlineInputBorder _border(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final hasLabel = widget.label != null && widget.label!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasLabel) ...[
          // Read as the name of the field itself, see below.
          ExcludeSemantics(
            child: Text(
              widget.label!,
              style: AppTypography.caption.copyWith(
                color: p.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Semantics(
          label: hasLabel ? widget.label : null,
          child: TextFormField(
            controller: widget.controller,
            initialValue: widget.controller == null ? widget.initialValue : null,
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            enabled: widget.enabled,
            readOnly: widget.readOnly,
            obscureText: _obscured,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            onChanged: widget.onChanged,
            onFieldSubmitted: widget.onSubmitted,
            validator: widget.validator,
            autovalidateMode: widget.autovalidateMode,
            maxLines: widget.obscureText ? 1 : widget.maxLines,
            minLines: widget.minLines,
            maxLength: widget.maxLength,
            inputFormatters: widget.inputFormatters,
            textCapitalization: widget.textCapitalization,
            autofillHints: widget.autofillHints,
            style: AppTypography.bodyMedium.copyWith(color: p.textPrimary),
            cursorColor: AppColors.primary,
            decoration: InputDecoration(
              hintText: widget.hintText,
              helperText: widget.helperText,
              errorText: widget.errorText,
              // Wrap on narrow screens instead of cutting the text off.
              helperMaxLines: 3,
              errorMaxLines: 3,
              filled: true,
              fillColor: p.surfaceDim,
              hintStyle: AppTypography.bodyMedium.copyWith(
                color: p.textSecondary.withValues(alpha: 0.7),
              ),
              helperStyle: AppTypography.caption.copyWith(color: p.textSecondary),
              errorStyle: AppTypography.caption.copyWith(color: AppColors.error),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              prefixIcon: widget.prefixIcon == null
                  ? null
                  : Icon(widget.prefixIcon, color: p.textSecondary, size: 20),
              suffixIcon: _buildSuffixIcon(p),
              enabledBorder: _border(p.border),
              focusedBorder: _border(AppColors.primary, width: 1.4),
              errorBorder: _border(AppColors.error),
              focusedErrorBorder: _border(AppColors.error, width: 1.4),
              disabledBorder: _border(p.border.withValues(alpha: 0.5)),
              border: _border(p.border),
            ),
          ),
        ),
      ],
    );
  }

  Widget? _buildSuffixIcon(CottonPalette p) {
    if (widget.enablePasswordToggle) {
      return IconButton(
        onPressed: () => setState(() => _obscured = !_obscured),
        icon: Icon(
          _obscured ? Icons.visibility_off_rounded : Icons.visibility_rounded,
          color: p.textSecondary,
          size: 20,
        ),
        tooltip: _obscured ? 'Show password' : 'Hide password',
        splashRadius: 20,
      );
    }

    if (widget.suffixIcon == null) return null;
    return Icon(widget.suffixIcon, color: p.textSecondary, size: 20);
  }
}
