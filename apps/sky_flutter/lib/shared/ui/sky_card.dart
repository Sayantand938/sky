import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/breakpoints.dart';

/// Web settings card: `rounded-2xl border border-line bg-surface-2 p-4 sm:p-5`.
class SkyCard extends StatelessWidget {
  const SkyCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    return Container(
      padding: padding ??
          EdgeInsets.all(context.atLeast(Breakpoints.sm) ? 20 : 16),
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.line),
      ),
      child: child,
    );
  }
}
