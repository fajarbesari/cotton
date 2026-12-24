import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/crypnote_palette.dart';

/// A themed data table wrapper for web/desktop.
class CrypnoteDataTable extends StatelessWidget {
  /// Creates a [CrypnoteDataTable].
  const CrypnoteDataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.empty,
  });

  final List<DataColumn> columns;
  final List<DataRow> rows;
  final Widget? empty;

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.surfaceDim,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.borderSubtle),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: rows.isEmpty && empty != null
            ? Padding(padding: const EdgeInsets.all(24), child: empty!)
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 600),
                  child: DataTable(
                    headingRowColor: WidgetStatePropertyAll(
                        p.surfaceBright.withValues(alpha: 0.45)),
                    dataRowColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.hovered)) {
                        return AppColors.primary.withValues(alpha: 0.05);
                      }
                      return Colors.transparent;
                    }),
                    headingTextStyle: AppTypography.caption.copyWith(
                      color: p.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                    dataTextStyle: AppTypography.bodyMedium
                        .copyWith(color: p.textPrimary, fontSize: 13),
                    dividerThickness: 0.6,
                    columns: columns,
                    rows: rows,
                  ),
                ),
              ),
      ),
    );
  }
}
