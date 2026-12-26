import 'package:cotton_ui/cotton_ui.dart';
import 'package:material_ui/material_ui.dart';

/// A secondary action under the main button of the authentication screens.
class AuthTextLink extends StatelessWidget {
  const AuthTextLink({super.key, required this.label, required this.onPressed});

  final String label;

  /// Disabled when null.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = CottonPalette.of(context);
    return TextButton(
      onPressed: onPressed,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: onPressed == null ? p.textSecondary : p.primaryOnSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
