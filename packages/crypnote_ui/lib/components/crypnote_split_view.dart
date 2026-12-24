import 'package:flutter/material.dart';

import '../theme/crypnote_palette.dart';

/// A simple master-detail split view for web/desktop.
class CrypnoteSplitView extends StatelessWidget {
  /// Creates a [CrypnoteSplitView].
  const CrypnoteSplitView({
    super.key,
    required this.master,
    required this.detail,
    this.masterWidth = 360,
    this.breakpoint = 900,
    this.emptyDetail,
  });

  final Widget master;
  final Widget? detail;
  final Widget? emptyDetail;
  final double masterWidth;
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= breakpoint;
        if (!wide) {
          return detail ?? master;
        }
        return Row(
          children: [
            SizedBox(
              width: masterWidth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(right: BorderSide(color: p.borderSubtle)),
                ),
                child: master,
              ),
            ),
            Expanded(child: detail ?? (emptyDetail ?? const SizedBox.shrink())),
          ],
        );
      },
    );
  }
}
