import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Web `SkyLogo.tsx` SVG asset, tinted to [color] at [size] logical pixels.
class SkyLogo extends StatelessWidget {
  const SkyLogo({super.key, this.size = 20, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effective = color ??
        DefaultTextStyle.of(context).style.color ??
        IconTheme.of(context).color ??
        const Color(0xFF000000);
    return SizedBox(
      width: size,
      height: size,
      child: SvgPicture.asset(
        'assets/sky_logo.svg',
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(effective, BlendMode.srcIn),
      ),
    );
  }
}
