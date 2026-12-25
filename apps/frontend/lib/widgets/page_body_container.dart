import 'package:cotton/core/utils/responsive.dart';
import 'package:material_ui/material_ui.dart';

/// Centers page content and applies responsive horizontal padding + max width.
class PageBodyContainer extends StatelessWidget {
  const PageBodyContainer({
    super.key,
    required this.child,
    this.maxWidth = CottonLayout.maxPageWidth,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final h = CottonLayout.pagePadding(width);
        final resolved = padding ?? EdgeInsets.symmetric(horizontal: h);
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Padding(padding: resolved, child: child),
          ),
        );
      },
    );
  }
}
