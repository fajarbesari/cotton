import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';

/// A segmented PIN/OTP input for vault unlock flows.
///
/// The boxes only draw the value. A single text field on top of them takes the
/// input, so fast typing never loses a digit to a focus change and backspace
/// works with every on-screen keyboard. The boxes shrink to fit narrow screens.
class CottonPinInput extends StatefulWidget {
  /// Creates a [CottonPinInput].
  const CottonPinInput({
    super.key,
    this.length = 6,
    this.controller,
    this.onCompleted,
    this.onChanged,
    this.onSubmitted,
    this.obscureText = true,
    this.enabled = true,
    this.autofocus = false,
    this.semanticLabel,
  });

  final int length;

  /// Holds the digits, for example to clear them after a wrong PIN.
  final TextEditingController? controller;

  /// Called once each time the last digit is entered.
  final ValueChanged<String>? onCompleted;
  final ValueChanged<String>? onChanged;

  /// Called when Enter or "Done" is pressed on the keyboard.
  final ValueChanged<String>? onSubmitted;
  final bool obscureText;
  final bool enabled;
  final bool autofocus;

  /// Name of the field for screen readers.
  final String? semanticLabel;

  @override
  State<CottonPinInput> createState() => _CottonPinInputState();
}

class _CottonPinInputState extends State<CottonPinInput> {
  static const double _boxSize = 48;
  static const double _gap = 6;

  TextEditingController? _ownController;
  final _node = FocusNode();

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());

  @override
  void dispose() {
    _ownController?.dispose();
    _node.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    widget.onChanged?.call(value);
    if (value.length == widget.length) widget.onCompleted?.call(value);
  }

  // Digits are only added and removed at the end.
  void _moveCursorToEnd() => _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: widget.length * (_boxSize + _gap) - _gap,
      ),
      child: Stack(
        children: [
          ExcludeSemantics(
            child: ListenableBuilder(
              listenable: Listenable.merge([_controller, _node]),
              builder: (context, _) => Row(
                children: [
                  for (var i = 0; i < widget.length; i++) ...[
                    if (i > 0) const SizedBox(width: _gap),
                    Expanded(child: _box(context, i)),
                  ],
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: Semantics(
              label: widget.semanticLabel,
              child: TextField(
                controller: _controller,
                focusNode: _node,
                enabled: widget.enabled,
                autofocus: widget.autofocus,
                obscureText: widget.obscureText,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                enableInteractiveSelection: false,
                showCursor: false,
                expands: false,
                style: const TextStyle(color: Colors.transparent),
                decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(widget.length),
                ],
                onTap: _moveCursorToEnd,
                onChanged: _onChanged,
                onSubmitted: widget.onSubmitted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(BuildContext context, int index) {
    final p = CottonPalette.of(context);
    final text = _controller.text;
    final active =
        _node.hasFocus && index == text.length.clamp(0, widget.length - 1);
    final digit = index >= text.length
        ? ''
        : widget.obscureText
            ? '•'
            : text[index];

    return Container(
      height: _boxSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.surfaceDim,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active ? AppColors.primary : p.border,
          width: active ? 1.4 : 1,
        ),
      ),
      child: Text(
        digit,
        textScaler: TextScaler.noScaling,
        style: AppTypography.titleMedium.copyWith(color: p.textPrimary),
      ),
    );
  }
}
