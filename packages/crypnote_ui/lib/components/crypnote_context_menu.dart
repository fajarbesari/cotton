import 'package:flutter/material.dart';

import '../theme/crypnote_palette.dart';

/// A simple right-click/context menu wrapper for web/desktop.
class CrypnoteContextMenu<T> extends StatelessWidget {
  /// Creates a [CrypnoteContextMenu].
  const CrypnoteContextMenu({
    super.key,
    required this.child,
    required this.items,
    required this.onSelected,
  });

  final Widget child;
  final List<PopupMenuEntry<T>> items;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return GestureDetector(
      onSecondaryTapDown: (details) async {
        final selected = await showMenu<T>(
          context: context,
          position: RelativeRect.fromLTRB(
            details.globalPosition.dx,
            details.globalPosition.dy,
            details.globalPosition.dx,
            details.globalPosition.dy,
          ),
          items: items,
          color: p.surfaceDim,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: p.borderSubtle),
          ),
        );
        if (selected != null) onSelected(selected);
      },
      child: child,
    );
  }
}
