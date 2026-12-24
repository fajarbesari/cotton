import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/cotton_palette.dart';

/// A card that displays a crypto asset summary including balances and trend.
///
/// Shows the asset identity, crypto/fiat balances, and either a percentage
/// change badge, a mini sparkline chart, or both.
class CryptoAssetCard extends StatelessWidget {
  /// Creates a [CryptoAssetCard].
  const CryptoAssetCard({
    super.key,
    required this.name,
    required this.symbol,
    required this.cryptoBalance,
    required this.fiatBalance,
    this.icon,
    this.changePercent,
    this.trendPoints,
    this.onTap,
    this.borderRadius = 16,
  });

  /// Asset name, e.g. "Bitcoin".
  final String name;

  /// Asset symbol, e.g. "BTC".
  final String symbol;

  /// Formatted crypto balance, e.g. "0.8421 BTC".
  final String cryptoBalance;

  /// Formatted fiat balance, e.g. "$52,430.20".
  final String fiatBalance;

  /// Optional leading icon/logo widget.
  final Widget? icon;

  /// Percentage change (positive or negative). Displayed as a colored badge.
  final double? changePercent;

  /// Optional data points for a mini sparkline trend chart.
  /// When provided, a compact chart is rendered on the right side.
  final List<double>? trendPoints;

  /// Called when the card is tapped.
  final VoidCallback? onTap;

  /// Corner radius.
  final double borderRadius;

  bool get _isPositive => (changePercent ?? 0) >= 0;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final radius = BorderRadius.circular(borderRadius);
    final trendColor = _isPositive ? AppColors.success : AppColors.error;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surfaceDim,
        borderRadius: radius,
        border: Border.all(color: p.borderSubtle, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          splashColor: AppColors.primary.withValues(alpha: 0.06),
          highlightColor: AppColors.primary.withValues(alpha: 0.04),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                _AssetAvatar(icon: icon, symbol: symbol),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.titleMedium.copyWith(
                                fontSize: 16,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            cryptoBalance,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.titleMedium.copyWith(
                              fontSize: 15,
                              color: p.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            symbol.toUpperCase(),
                            style: AppTypography.caption.copyWith(
                              color: p.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              fiatBalance,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyMedium.copyWith(
                                color: p.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (changePercent != null)
                            _ChangeBadge(
                              percent: changePercent!,
                              positive: _isPositive,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (trendPoints != null && trendPoints!.length >= 2) ...[
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 72,
                    height: 36,
                    child: _Sparkline(points: trendPoints!, color: trendColor),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AssetAvatar extends StatelessWidget {
  const _AssetAvatar({required this.icon, required this.symbol});

  final Widget? icon;
  final String symbol;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: p.surfaceBright.withValues(alpha: 0.8),
        border: Border.all(color: p.borderSubtle, width: 1),
      ),
      child: Center(
        child: icon ??
            Text(
              symbol.isNotEmpty ? symbol.substring(0, 1).toUpperCase() : '?',
              style: AppTypography.titleMedium.copyWith(
                color: AppColors.primary,
                fontSize: 18,
              ),
            ),
      ),
    );
  }
}

class _ChangeBadge extends StatelessWidget {
  const _ChangeBadge({required this.percent, required this.positive});

  final double percent;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final color = positive ? AppColors.success : AppColors.error;
    final sign = positive ? '+' : '';
    final text = '$sign${percent.toStringAsFixed(2)}%';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            positive
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 3),
          Text(
            text,
            style: AppTypography.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _Sparkline extends StatelessWidget {
  const _Sparkline({required this.points, required this.color});

  final List<double> points;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SparklinePainter(points: points, color: color),
      size: Size.infinite,
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.points, required this.color});

  final List<double> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final minVal = points.reduce(math.min);
    final maxVal = points.reduce(math.max);
    final range = (maxVal - minVal) == 0 ? 1.0 : (maxVal - minVal);

    final dx = size.width / (points.length - 1);
    final path = Path();

    for (var i = 0; i < points.length; i++) {
      final x = dx * i;
      final y = size.height - ((points[i] - minVal) / range) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final linePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPath = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0.0)],
      ).createShader(Offset.zero & size)
      ..style = PaintingStyle.fill;

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, linePaint);

    final lastX = size.width;
    final lastY = size.height - ((points.last - minVal) / range) * size.height;
    canvas.drawCircle(Offset(lastX, lastY), 2.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.color != color;
  }
}
