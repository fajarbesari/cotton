import 'package:flutter/material.dart';

import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';
import 'crypnote_breadcrumbs.dart';

/// A page header with title, subtitle, breadcrumbs and actions.
class CrypnotePageHeader extends StatelessWidget {
  /// Creates a [CrypnotePageHeader].
  const CrypnotePageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.breadcrumbs,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final List<CrypnoteBreadcrumb>? breadcrumbs;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > 700;
        final titleBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (breadcrumbs != null && breadcrumbs!.isNotEmpty) ...[
              CrypnoteBreadcrumbs(items: breadcrumbs!),
              const SizedBox(height: 8),
            ],
            Text(title,
                style: AppTypography.headlineLarge
                    .copyWith(color: p.textPrimary, fontSize: 28)),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(subtitle!,
                  style: AppTypography.bodyMedium
                      .copyWith(color: p.textSecondary)),
            ],
          ],
        );
        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: titleBlock),
            if (actions.isNotEmpty) ...[
              const SizedBox(width: 16),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ],
        );
      },
    );
  }
}
