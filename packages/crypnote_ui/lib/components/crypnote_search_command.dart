import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';
import 'crypnote_button.dart';
import 'crypnote_text_field.dart';

/// Shows a simple command/search dialog (Ctrl+K style).
Future<T?> showCrypnoteSearchCommand<T>({
  required BuildContext context,
  required List<CrypnoteCommandItem<T>> items,
  String hintText = 'Search notes, assets, actions...',
}) {
  return showDialog<T>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (context) =>
        _SearchCommandDialog<T>(items: items, hintText: hintText),
  );
}

/// Command palette item.
class CrypnoteCommandItem<T> {
  const CrypnoteCommandItem({
    required this.value,
    required this.title,
    this.subtitle,
    this.icon = Icons.search_rounded,
  });
  final T value;
  final String title;
  final String? subtitle;
  final IconData icon;
}

class _SearchCommandDialog<T> extends StatefulWidget {
  const _SearchCommandDialog({required this.items, required this.hintText});
  final List<CrypnoteCommandItem<T>> items;
  final String hintText;

  @override
  State<_SearchCommandDialog<T>> createState() =>
      _SearchCommandDialogState<T>();
}

class _SearchCommandDialogState<T> extends State<_SearchCommandDialog<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final filtered = widget.items.where((e) {
      final q = _query.toLowerCase();
      return e.title.toLowerCase().contains(q) ||
          (e.subtitle ?? '').toLowerCase().contains(q);
    }).toList();

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
        child: Container(
          decoration: BoxDecoration(
            color: p.surfaceDim,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.borderSubtle),
            boxShadow: [
              BoxShadow(
                  color: p.shadow, blurRadius: 28, offset: const Offset(0, 12))
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: CrypnoteTextField(
                  hintText: widget.hintText,
                  prefixIcon: Icons.search_rounded,
                  onChanged: (v) => setState(() => _query = v),
                  autofocus: true,
                ),
              ),
              Divider(color: p.border, height: 1),
              Flexible(
                child: filtered.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('No results',
                            style: AppTypography.bodyMedium
                                .copyWith(color: p.textSecondary)),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          return ListTile(
                            leading: Icon(item.icon, color: AppColors.primary),
                            title: Text(item.title,
                                style: AppTypography.bodyMedium
                                    .copyWith(color: p.textPrimary)),
                            subtitle: item.subtitle == null
                                ? null
                                : Text(item.subtitle!,
                                    style: AppTypography.caption
                                        .copyWith(color: p.textSecondary)),
                            onTap: () => Navigator.of(context).pop(item.value),
                          );
                        },
                      ),
              ),
              Divider(color: p.border, height: 1),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: CrypnoteButton(
                    label: 'Close',
                    variant: CrypnoteButtonVariant.text,
                    onPressed: () => Navigator.of(context).pop(),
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
