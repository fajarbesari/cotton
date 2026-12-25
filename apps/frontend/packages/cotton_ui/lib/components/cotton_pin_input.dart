import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';

/// A segmented PIN/OTP input for vault unlock flows.
class CottonPinInput extends StatefulWidget {
  /// Creates a [CottonPinInput].
  const CottonPinInput({
    super.key,
    this.length = 6,
    this.onCompleted,
    this.onChanged,
    this.obscureText = true,
    this.enabled = true,
  });

  final int length;
  final ValueChanged<String>? onCompleted;
  final ValueChanged<String>? onChanged;
  final bool obscureText;
  final bool enabled;

  @override
  State<CottonPinInput> createState() => _CottonPinInputState();
}

class _CottonPinInputState extends State<CottonPinInput> {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _nodes;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(widget.length, (_) => TextEditingController());
    _nodes = List.generate(widget.length, (_) => FocusNode());
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  String get _value => _controllers.map((c) => c.text).join();

  void _onChanged(int index, String value) {
    if (value.length > 1) {
      final chars = value.replaceAll(RegExp(r'\D'), '').split('');
      for (var i = 0; i < widget.length; i++) {
        _controllers[i].text = i < chars.length ? chars[i] : '';
      }
      final last = (chars.length - 1).clamp(0, widget.length - 1);
      _nodes[last].requestFocus();
      setState(() {});
      widget.onChanged?.call(_value);
      if (_value.length == widget.length) widget.onCompleted?.call(_value);
      return;
    }

    if (value.isNotEmpty && index < widget.length - 1) {
      _nodes[index + 1].requestFocus();
    }
    setState(() {});
    widget.onChanged?.call(_value);
    if (_value.length == widget.length && !_value.contains('')) {
      widget.onCompleted?.call(_value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(widget.length, (index) {
        final focused = _nodes[index].hasFocus;
        return SizedBox(
          width: 48,
          child: KeyboardListener(
            focusNode: FocusNode(skipTraversal: true),
            onKeyEvent: (event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.backspace &&
                  _controllers[index].text.isEmpty &&
                  index > 0) {
                _nodes[index - 1].requestFocus();
                _controllers[index - 1].clear();
                setState(() {});
              }
            },
            child: TextField(
              controller: _controllers[index],
              focusNode: _nodes[index],
              enabled: widget.enabled,
              textAlign: TextAlign.center,
              obscureText: widget.obscureText,
              keyboardType: TextInputType.number,
              maxLength: 1,
              style: AppTypography.titleMedium.copyWith(color: p.textPrimary),
              decoration: InputDecoration(
                counterText: '',
                filled: true,
                fillColor: p.surfaceDim,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      BorderSide(color: focused ? AppColors.primary : p.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      const BorderSide(color: AppColors.primary, width: 1.4),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: p.border),
                ),
              ),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (v) => _onChanged(index, v),
            ),
          ),
        );
      }),
    );
  }
}
