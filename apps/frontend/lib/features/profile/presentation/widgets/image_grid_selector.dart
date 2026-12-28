import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// A responsive grid for choosing one of the preset avatars.
///
/// The currently applied avatar is passed as [initialItem] and highlighted
/// with a thicker border plus a check badge, so selection is never conveyed
/// by color alone. Columns adapt to the available width (3-5 across).
class ImageGridSelector extends HookConsumerWidget {
  const ImageGridSelector({
    super.key,
    required this.items,
    required this.initialItem,
    required this.onSelected,
  });

  /// The preset avatars to show.
  final List<ImageProvider> items;

  /// The avatar that is currently applied, used to preselect a cell.
  final ImageProvider? initialItem;

  /// Called when the user taps a preset.
  final ValueChanged<ImageProvider> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = useState<ImageProvider?>(initialItem);
    final p = CottonPalette.of(context);
    final l10n = AppLocalizations.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 96)
            .floor()
            .clamp(3, 5)
            .toInt();
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 4),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            childAspectRatio: 1,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final isSelected = item == selected.value;
            final label =
                l10n?.avatarPresetSemantics(index + 1) ??
                'Preset avatar ${index + 1}';
            void select() {
              selected.value = item;
              onSelected(item);
            }

            return Semantics(
              button: true,
              selected: isSelected,
              label: label,
              // Repeated here: excluding the child drops its tap action too.
              onTap: select,
              excludeSemantics: true,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: select,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected ? p.primaryOnSurface : p.borderSubtle,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipOval(
                          child: Image(image: item, fit: BoxFit.cover),
                        ),
                        if (isSelected)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: p.primaryOnSurface,
                                shape: BoxShape.circle,
                                border: Border.all(color: p.surface, width: 2),
                              ),
                              child: Icon(
                                Icons.check_rounded,
                                size: 14,
                                color: p.surface,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
