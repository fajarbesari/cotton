import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';

class CardDashboard extends StatelessWidget {
  const CardDashboard({
    super.key,
    required this.dashboard,
    required this.icon,
    required this.label,
    required this.description,
    this.color,
    this.isLoading = false,
  });

  final String dashboard;
  final IconData icon;
  final String label;
  final String description;
  final Color? color;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    final valueStyle = Theme.of(context).textTheme.headlineMedium?.copyWith(
          color: p.textPrimary,
          fontWeight: FontWeight.w700,
        );
    final labelStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
          color: p.textPrimary,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        );
    final descStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: p.textSecondary,
        );

    return CottonCard(
      backgroundColor: color ?? p.surfaceDim,
      borderColor: p.borderSubtle,
      showBorder: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: p.primaryOnSurface, size: 20),
            ),
          ),
          // No flex here: CottonCard gives its child unbounded height.
          const SizedBox(height: 16),
          if (isLoading)
            const CottonSkeleton(height: 32, width: 56)
          else
            Text(dashboard, style: valueStyle),
          const SizedBox(height: 4),
          Text(
            label.toUpperCase(),
            style: labelStyle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Text(
            description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: descStyle,
          ),
        ],
      ),
    );
  }
}
