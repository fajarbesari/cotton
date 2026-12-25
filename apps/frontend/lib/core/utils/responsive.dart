class CottonBreakpoints {
  const CottonBreakpoints._();

  static const double compact = 600;
  static const double medium = 1024;
  static const double expanded = 1440;
}

class CottonLayout {
  const CottonLayout._();

  static const double maxFormWidth = 720;
  static const double maxPageWidth = 1120;
  static const double maxDashboardWidth = 1280;

  static bool isCompact(double width) => width < CottonBreakpoints.compact;
  static bool isMedium(double width) =>
      width >= CottonBreakpoints.compact && width < CottonBreakpoints.medium;
  static bool isExpanded(double width) => width >= CottonBreakpoints.medium;
  static bool isWide(double width) => width >= CottonBreakpoints.expanded;

  static bool showBottomNav(double width) => width < CottonBreakpoints.medium;
  static bool showSidebar(double width) => width >= CottonBreakpoints.medium;

  static double pagePadding(double width) {
    if (width >= CottonBreakpoints.expanded) return 32;
    if (width >= CottonBreakpoints.medium) return 24;
    if (width >= CottonBreakpoints.compact) return 20;
    return 16;
  }

  static double gridMaxWidth(double width) =>
      isWide(width) ? maxDashboardWidth : maxPageWidth;
}
