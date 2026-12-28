// for implementing shell route, persisted navbar
import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/features/cotton/presentation/screens/modify_encryptor_screen.dart';
import 'package:cotton/features/profile/presentation/screens/modify_profile_screen.dart';
import 'package:cotton/features/profile/presentation/screens/profile_screen.dart';
import 'package:cotton/features/profile/presentation/widgets/about_lisence_dialog.dart';
import 'package:cotton/features/profile/presentation/widgets/logout_dialog.dart';
import 'package:cotton/l10n/app_localization.dart';

import '../features/cotton/presentation/screens/create_encrypt_screen.dart';
import '../features/cotton/presentation/screens/cotton_screen.dart';
import '../features/cotton/presentation/screens/encryptbox_collection_screen.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

class ScaffoldWithNavigation extends StatefulWidget {
  const ScaffoldWithNavigation({
    super.key,
    required this.statefulNavigationShell,
  });

  final StatefulNavigationShell statefulNavigationShell;

  @override
  State<ScaffoldWithNavigation> createState() => _ScaffoldWithNavigationState();
}

class _ScaffoldWithNavigationState extends State<ScaffoldWithNavigation> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = [
      _NavDest(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        label: l10n?.navHome ?? 'Home',
      ),
      _NavDest(
        icon: Icons.shield_outlined,
        selectedIcon: Icons.shield_rounded,
        label: l10n?.navVault ?? 'Vault',
      ),
      _NavDest(
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
        label: l10n?.navProfile ?? 'Profile',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final showSidebar =
            constraints.maxWidth >= CottonBreakpoints.medium; // >=1024
        if (showSidebar) {
          return Scaffold(
            body: Row(
              children: [
                CottonSidebar(
                  collapsed: _collapsed,
                  onToggleCollapsed: () =>
                      setState(() => _collapsed = !_collapsed),
                  items: [
                    for (final item in items)
                      CottonDrawerItem(
                        icon: item.icon,
                        selectedIcon: item.selectedIcon,
                        label: item.label,
                      ),
                  ],
                  selectedIndex: widget.statefulNavigationShell.currentIndex,
                  onItemSelected: widget.statefulNavigationShell.goBranch,
                ),
                // Pages block the semantics of everything painted before
                // them. Their own container keeps the sidebar readable.
                Expanded(
                  child: Semantics(
                    container: true,
                    child: widget.statefulNavigationShell,
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          extendBody: true,
          body: widget.statefulNavigationShell,
          bottomNavigationBar: CottonBottomNavBar(
            onTap: (value) =>
                widget.statefulNavigationShell.goBranch(value),
            currentIndex: widget.statefulNavigationShell.currentIndex,
            items: [
              for (final item in items)
                CottonNavItem(
                  icon: item.icon,
                  activeIcon: item.selectedIcon,
                  label: item.label,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _NavDest {
  const _NavDest({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

final List<NavigationBottomBar> navbar = [
  NavigationBottomBar(
    path: '/cotton',
    child: CottonScreen(),
    label: 'Home',
    icon: Icons.home_outlined,
    activatedIcon: Icons.home_rounded,
  ),
  NavigationBottomBar(
    path: '/encryption',
    child: EncryptionBoxCollectionScreen(),
    label: 'Vault',
    icon: Icons.shield_outlined,
    activatedIcon: Icons.shield_rounded,
    routes: [
      GoRoute(path: '/create', builder: (_, _) => CreateCottonScreen()),
    ],
  ),
  NavigationBottomBar(
    path: '/profile',
    child: ProfileScreen(),
    label: 'Profile',
    icon: Icons.person_outline_rounded,
    activatedIcon: Icons.person_rounded,
    routes: [
      GoRoute(
        path: '/aboutAndLisence',
        builder: (context, state) => AboutAndLisenceDialog(),
      ),
      GoRoute(
        path: '/modifyProfile',
        builder: (context, state) => ModifyProfileScreen(),
      ),
      GoRoute(
        path: '/modifyEncryptor',
        builder: (context, state) => ModifyEncryptorScreen(),
      ),
      GoRoute(path: '/logout', builder: (context, state) => LogoutDialog()),
    ],
  ),
];

class NavigationBottomBar {
  final String path;
  final Widget child;
  final String label;
  final IconData icon;
  final IconData activatedIcon;
  final List<GoRoute>? routes;

  NavigationBottomBar({
    required this.path,
    required this.child,
    required this.label,
    required this.icon,
    required this.activatedIcon,
    this.routes,
  });
}
