import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'lucide_icons.dart';

/// A Lucide icon (same SVGs the web renders via lucide-react), tinted to
/// [color] at [size] logical pixels.
class SkyIcon extends StatelessWidget {
  const SkyIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color,
    this.strokeWidth,
  });

  /// Icon key in [lucideSvgs], e.g. 'settings' or 'arrow-left'.
  final String name;
  final double size;
  final Color? color;
  final double? strokeWidth;

  @override
  Widget build(BuildContext context) {
    final effective = color ??
        DefaultTextStyle.of(context).style.color ??
        IconTheme.of(context).color ??
        const Color(0xFF000000);
    final filter = ColorFilter.mode(effective, BlendMode.srcIn);
    var svg = lucideSvgs[name];
    if (svg == null) return SizedBox(width: size, height: size);
    final sw = strokeWidth;
    if (sw != null && sw != 2) {
      svg = svg.replaceAll('stroke-width="2"', 'stroke-width="$sw"');
    }
    return UnconstrainedBox(
      child: SizedBox(
        width: size,
        height: size,
        child: SvgPicture.string(
          svg,
          width: size,
          height: size,
          colorFilter: filter,
        ),
      ),
    );
  }
}
