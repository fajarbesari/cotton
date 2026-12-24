import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// Data model for a [CrypnoteDrawer] menu item.
class CrypnoteDrawerItem {
  /// Creates a [CrypnoteDrawerItem].
  const CrypnoteDrawerItem({
    required this.icon,
    required this.label,
    this.badge,
    this.selectedIcon,
  });

  /// Leading icon.
  final IconData icon;

  /// Selected icon override.
  final IconData? selectedIcon;

  /// Menu label.
  final String label;

  /// Optional trailing badge text.
  final String? badge;
}

/// A themed side drawer for vault navigation and security actions.
class CrypnoteDrawer extends StatelessWidget {
  /// Creates a [CrypnoteDrawer].
  const CrypnoteDrawer({
    super.key,
    required this.items,
    this.selectedIndex = 0,
    this.onItemSelected,
    this.header,
    this.userName = 'Crypnote User',
    this.userSubtitle = 'Encrypted vault active',
    this.avatar,
    this.footer,
    this.onLockVault,
    this.onLogout,
  });

  /// Menu items.
  final List<CrypnoteDrawerItem> items;

  /// Selected menu index.
  final int selectedIndex;

  /// Called when an item is tapped.
  final ValueChanged<int>? onItemSelected;

  /// Optional custom header.
  final Widget? header;

  /// Display name.
  final String userName;

  /// Subtitle/status text.
  final String userSubtitle;

  /// Optional avatar widget.
  final Widget? avatar;

  /// Optional footer widget.
  final Widget? footer;

  /// Lock vault action.
  final VoidCallback? onLockVault;

  /// Logout action.
  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Drawer(
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: header ??
                  _DefaultHeader(
                    userName: userName,
                    userSubtitle: userSubtitle,
                    avatar: avatar,
                  ),
            ),
            Divider(color: p.border, height: 1),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  final selected = index == selectedIndex;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _DrawerTile(
                      item: item,
                      selected: selected,
                      onTap: () {
                        onItemSelected?.call(index);
                        Navigator.of(context).maybePop();
                      },
                    ),
                  );
                },
              ),
            ),
            Divider(color: p.border, height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                children: [
                  if (footer != null) ...[
                    footer!,
                    const SizedBox(height: 8),
                  ],
                  if (onLockVault != null)
                    _ActionTile(
                      icon: Icons.lock_outline_rounded,
                      label: 'Lock vault',
                      color: AppColors.warning,
                      onTap: onLockVault!,
                    ),
                  if (onLogout != null)
                    _ActionTile(
                      icon: Icons.logout_rounded,
                      label: 'Logout',
                      color: AppColors.error,
                      onTap: onLogout!,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DefaultHeader extends StatelessWidget {
  const _DefaultHeader({
    required this.userName,
    required this.userSubtitle,
    this.avatar,
  });

  final String userName;
  final String userSubtitle;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surfaceDim,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.borderSubtle),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  AppColors.primary.withValues(alpha: 0.25),
                  AppColors.accentEmerald.withValues(alpha: 0.18),
                ],
              ),
              border: Border.all(color: p.borderSubtle),
            ),
            child: Center(
              child: avatar ??
                  const Icon(Icons.person_rounded, color: AppColors.primary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.titleMedium.copyWith(
                    color: p.textPrimary,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  userSubtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(color: p.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final CrypnoteDrawerItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    final color = selected ? AppColors.primary : p.textSecondary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? AppColors.primary.withValues(alpha: 0.28)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(selected ? (item.selectedIcon ?? item.icon) : item.icon,
                  color: color, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.label,
                  style: AppTypography.bodyMedium.copyWith(
                    color: selected ? p.textPrimary : p.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (item.badge != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    item.badge!,
                    style: AppTypography.caption
                        .copyWith(color: AppColors.primary, fontSize: 11),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Icon(icon, color: color, size: 20),
      title: Text(
        label,
        style: AppTypography.bodyMedium
            .copyWith(color: color, fontWeight: FontWeight.w600),
      ),
      dense: true,
      visualDensity: VisualDensity.compact,
    );
  }
}
