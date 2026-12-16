import 'package:material_ui/material_ui.dart';

/// Tailwind breakpoints in force in `apps/sky_web` (defaults; no
/// `--breakpoint-*` overrides in index.css).
abstract final class Breakpoints {
  static const double sm = 640, md = 768, lg = 1024, xl = 1280;
}

extension BreakpointContext on BuildContext {
  /// Viewport width, like a CSS media query.
  bool atLeast(double breakpoint) =>
      MediaQuery.sizeOf(this).width >= breakpoint;
}
