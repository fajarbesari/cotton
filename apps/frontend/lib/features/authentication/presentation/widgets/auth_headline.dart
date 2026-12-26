import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';

/// The icon, title and subtitle at the top of the sign-in, registration and
/// email verification screens.
class AuthHeadline extends StatelessWidget {
  const AuthHeadline({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: p.primaryOnSurface, size: 28),
        ),
        const SizedBox(height: 20),
        Text(
          title,
          style: Theme.of(context).textTheme.headlineLarge?.copyWith(
            color: p.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: AppTypography.bodyMedium.copyWith(
            color: p.textSecondary,
            fontSize: 16,
          ),
        ),
      ],
    );
  }
}
