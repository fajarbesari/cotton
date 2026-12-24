import 'package:material_ui/material_ui.dart';

import '../theme/cotton_palette.dart';

/// A simple skeleton loading placeholder.
class CottonSkeleton extends StatefulWidget {
  /// Creates a [CottonSkeleton].
  const CottonSkeleton({
    super.key,
    this.width,
    this.height = 14,
    this.borderRadius = 10,
  });

  /// Creates a circular skeleton.
  const CottonSkeleton.circle({super.key, double size = 40})
      : width = size,
        height = size,
        borderRadius = 999;

  final double? width;
  final double height;
  final double borderRadius;

  @override
  State<CottonSkeleton> createState() => _CottonSkeletonState();
}

class _CottonSkeletonState extends State<CottonSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1200))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(
          CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: p.surfaceBright.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      ),
    );
  }
}

/// A convenience skeleton card layout.
class CottonSkeletonCard extends StatelessWidget {
  /// Creates a [CottonSkeletonCard].
  const CottonSkeletonCard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surfaceDim,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.borderSubtle),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CottonSkeleton.circle(size: 40),
              SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    CottonSkeleton(width: 140),
                    SizedBox(height: 8),
                    CottonSkeleton(width: 90)
                  ])),
            ],
          ),
          SizedBox(height: 14),
          CottonSkeleton(height: 12),
          SizedBox(height: 8),
          CottonSkeleton(height: 12, width: 220),
        ],
      ),
    );
  }
}
