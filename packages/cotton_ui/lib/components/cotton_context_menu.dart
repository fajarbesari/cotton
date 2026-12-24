import 'package:material_ui/material_ui.dart';

import '../theme/cotton_palette.dart';

/// A simple right-click/context menu wrapper for web/desktop.
class CottonContextMenu<T> extends StatelessWidget {
  /// Creates a [CottonContextMenu].
  const CottonContextMenu({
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
    final p = CottonPalette.of(context);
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
