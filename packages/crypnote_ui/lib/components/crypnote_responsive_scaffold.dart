import 'package:flutter/material.dart';

import '../theme/crypnote_palette.dart';
import 'crypnote_drawer.dart';
import 'crypnote_sidebar.dart';

/// A responsive scaffold: sidebar on desktop/web, drawer on mobile.
class CrypnoteResponsiveScaffold extends StatelessWidget {
  /// Creates a [CrypnoteResponsiveScaffold].
  const CrypnoteResponsiveScaffold({
    super.key,
    required this.body,
    required this.items,
    required this.selectedIndex,
    required this.onItemSelected,
    this.appBar,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.sidebarHeader,
    this.sidebarFooter,
    this.breakpoint = 900,
    this.drawer,
  });

  final Widget body;
  final List<CrypnoteDrawerItem> items;
  final int selectedIndex;
  final ValueChanged<int> onItemSelected;
  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;
  final Widget? sidebarHeader;
  final Widget? sidebarFooter;
  final double breakpoint;
  final Widget? drawer;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= breakpoint;
        if (isDesktop) {
          return Scaffold(
            backgroundColor: p.surface,
            appBar: appBar,
            floatingActionButton: floatingActionButton,
            body: Row(
              children: [
                CrypnoteSidebar(
                  items: items,
                  selectedIndex: selectedIndex,
                  onItemSelected: onItemSelected,
                  header: sidebarHeader,
                  footer: sidebarFooter,
                ),
                Expanded(child: body),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: p.surface,
          appBar: appBar,
          drawer: drawer ??
              CrypnoteDrawer(
                items: items,
                selectedIndex: selectedIndex,
                onItemSelected: onItemSelected,
              ),
          floatingActionButton: floatingActionButton,
          bottomNavigationBar: bottomNavigationBar,
          body: body,
        );
      },
    );
  }
}
