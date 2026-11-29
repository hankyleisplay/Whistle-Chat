import 'package:flutter/widgets.dart';

/// Shared responsive layout breakpoints for mobile, tablet, and desktop/web.
abstract final class ResponsiveBreakpoints {
  static const double tablet = 720;
  static const double desktop = 1040;

  static bool isCompact(double width) => width < tablet;
  static bool isMedium(double width) => width >= tablet && width < desktop;
  static bool isExpanded(double width) => width >= desktop;
}

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;
  bool get isCompactLayout => ResponsiveBreakpoints.isCompact(screenWidth);
  bool get isExpandedLayout => ResponsiveBreakpoints.isExpanded(screenWidth);
}
