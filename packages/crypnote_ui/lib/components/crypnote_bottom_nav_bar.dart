import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// Data model for a [CrypnoteBottomNavBar] destination.
class CrypnoteNavItem {
  /// Creates a [CrypnoteNavItem].
  const CrypnoteNavItem({
    required this.icon,
    required this.label,
    this.activeIcon,
  });

  /// Icon shown when the item is inactive.
  final IconData icon;

  /// Icon shown when the item is active. Falls back to [icon].
  final IconData? activeIcon;

  /// Label displayed below the icon.
  final String label;
}

/// A floating, blurred bottom navigation bar with neon cyan active indicators.
///
/// Designed for Crypnote's vault aesthetic.
class CrypnoteBottomNavBar extends StatelessWidget {
  /// Creates a [CrypnoteBottomNavBar].
  const CrypnoteBottomNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 16),
    this.height = 76,
  }) : assert(items.length >= 2, 'Provide at least 2 navigation items.');

  /// Navigation destinations.
  final List<CrypnoteNavItem> items;

  /// The currently selected item index.
  final int currentIndex;

  /// Called when an item is tapped.
  final ValueChanged<int> onTap;

  /// Outer margin that creates the floating effect.
  final EdgeInsets margin;

  /// Bar height.
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final radius = BorderRadius.circular(24);
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final resolvedMargin = EdgeInsets.fromLTRB(
      margin.left,
      margin.top,
      margin.right,
      margin.bottom + (bottomInset > 0 ? bottomInset * 0.2 : 0),
    );

    return Padding(
      padding: resolvedMargin,
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: p.surface.withValues(alpha: 0.86),
              borderRadius: radius,
              border: Border.all(color: p.borderSubtle, width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.10),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  blurRadius: 20,
                  spreadRadius: 0,
                ),
              ],
            ),
            child: Row(
              children: List.generate(items.length, (index) {
                final item = items[index];
                final selected = index == currentIndex;
                return Expanded(
                  child: _NavBarItem(
                    item: item,
                    selected: selected,
                    onTap: () => onTap(index),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavBarItem extends StatelessWidget {
  const _NavBarItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final CrypnoteNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final color = selected ? AppColors.primary : p.textSecondary;
    final iconData = selected ? (item.activeIcon ?? item.icon) : item.icon;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        splashColor: AppColors.primary.withValues(alpha: 0.08),
        highlightColor: AppColors.primary.withValues(alpha: 0.04),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primary.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? AppColors.primary.withValues(alpha: 0.35)
                        : Colors.transparent,
                    width: 1,
                  ),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.20),
                            blurRadius: 14,
                            spreadRadius: 0,
                          ),
                        ]
                      : const [],
                ),
                child: Icon(iconData, size: 22, color: color),
              ),
              const SizedBox(height: 4),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(
                  color: color,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Alias matching the design spec name.
class CrypnoteFloatingBottomNavBar extends CrypnoteBottomNavBar {
  /// Creates a [CrypnoteFloatingBottomNavBar].
  const CrypnoteFloatingBottomNavBar({
    super.key,
    required super.items,
    required super.currentIndex,
    required super.onTap,
    super.margin,
    super.height,
  });
}
