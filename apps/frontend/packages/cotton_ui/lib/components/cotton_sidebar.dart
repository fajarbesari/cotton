import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';
import 'cotton_drawer.dart';

/// A persistent sidebar for desktop/web layouts.
class CottonSidebar extends StatelessWidget {
  /// Creates a [CottonSidebar].
  const CottonSidebar({
    super.key,
    required this.items,
    this.selectedIndex = 0,
    this.onItemSelected,
    this.collapsed = false,
    this.onToggleCollapsed,
    this.header,
    this.footer,
    this.width = 260,
    this.collapsedWidth = 84,
  });

  final List<CottonDrawerItem> items;
  final int selectedIndex;
  final ValueChanged<int>? onItemSelected;
  final bool collapsed;
  final VoidCallback? onToggleCollapsed;
  final Widget? header;
  final Widget? footer;
  final double width;
  final double collapsedWidth;

  Widget _logoBox(CottonPalette p) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: AppColors.primary.withValues(alpha: 0.12),
        border: Border.all(color: p.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(6),
      child: Image.asset(
        'assets/images/logo.png',
        fit: BoxFit.contain,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final w = collapsed ? collapsedWidth : width;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: w,
      decoration: BoxDecoration(
        color: p.surfaceDim,
        border: Border(right: BorderSide(color: p.borderSubtle)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: collapsed
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _logoBox(p),
                        if (onToggleCollapsed != null) ...[
                          const SizedBox(height: 4),
                          IconButton(
                            onPressed: onToggleCollapsed,
                            icon: Icon(
                              Icons.chevron_right_rounded,
                              color: p.textSecondary,
                            ),
                            tooltip: 'Expand sidebar',
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ],
                    )
                  : Row(
                      children: [
                        _logoBox(p),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Cotton',
                            style: AppTypography.titleMedium
                                .copyWith(color: p.textPrimary),
                          ),
                        ),
                        if (onToggleCollapsed != null)
                          IconButton(
                            onPressed: onToggleCollapsed,
                            icon: Icon(
                              Icons.chevron_left_rounded,
                              color: p.textSecondary,
                            ),
                            tooltip: 'Collapse sidebar',
                          ),
                      ],
                    ),
            ),
            if (header != null && !collapsed)
              Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: header!),
            Divider(color: p.border, height: 1),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  final selected = index == selectedIndex;
                  final color = selected ? AppColors.primary : p.textSecondary;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Semantics(
                      container: true,
                      button: true,
                      selected: selected,
                      child: Tooltip(
                        message: collapsed ? item.label : '',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => onItemSelected?.call(index),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: EdgeInsets.symmetric(
                                horizontal: collapsed ? 0 : 12, vertical: 12),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.primary.withValues(alpha: 0.10)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: selected
                                      ? AppColors.primary
                                          .withValues(alpha: 0.28)
                                      : Colors.transparent),
                            ),
                            child: Row(
                              mainAxisAlignment: collapsed
                                  ? MainAxisAlignment.center
                                  : MainAxisAlignment.start,
                              children: [
                                Icon(
                                    selected
                                        ? (item.selectedIcon ?? item.icon)
                                        : item.icon,
                                    color: color,
                                    size: 20),
                                if (!collapsed) ...[
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      item.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.bodyMedium.copyWith(
                                        color: selected
                                            ? p.textPrimary
                                            : p.textSecondary,
                                        fontWeight: selected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (item.badge != null)
                                    Text(item.badge!,
                                        style: AppTypography.caption.copyWith(
                                            color: AppColors.primary)),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (footer != null && !collapsed)
              Padding(padding: const EdgeInsets.all(12), child: footer!),
          ],
        ),
      ),
    );
  }
}
