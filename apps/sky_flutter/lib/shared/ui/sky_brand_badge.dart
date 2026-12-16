import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import 'sky_logo.dart';

/// Web `.brand-badge` circle around [SkyLogo] (header 36/20, empty 56/32).
class SkyBrandBadge extends StatelessWidget {
  const SkyBrandBadge({
    super.key,
    this.size = 36,
    this.logoSize,
    this.elevation = 1,
  });

  final double size;
  final double? logoSize;
  final int elevation;

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final background = colors.isDark ? colors.primary : colors.surface3;
    final foreground = colors.isDark ? colors.onPrimary : colors.ink;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
        border: colors.isDark ? null : Border.all(color: colors.lineStrong),
        boxShadow: elevation == 2 ? colors.elevation2 : colors.elevation1,
      ),
      child: SkyLogo(size: logoSize ?? size * 0.57, color: foreground),
    );
  }
}
