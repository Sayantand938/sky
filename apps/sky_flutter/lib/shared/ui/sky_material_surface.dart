import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Paints the web `.material-surface` background:
/// `radial-gradient(120% 72% at 50% 0%, canvas-glow 0%, canvas 56%)`.
class SkyMaterialSurface extends StatelessWidget {
  const SkyMaterialSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    return CustomPaint(
      painter: _MaterialSurfacePainter(
        glow: colors.canvasGlow,
        canvas: colors.canvas,
      ),
      child: child,
    );
  }
}

class _MaterialSurfacePainter extends CustomPainter {
  const _MaterialSurfacePainter({required this.glow, required this.canvas});

  final Color glow;
  final Color canvas;

  @override
  void paint(Canvas canvasPainter, Size size) {
    if (size.isEmpty) return;
    final rx = size.width * 1.2;
    final ry = size.height * 0.72;
    final scaleY = ry == 0 ? 1.0 : ry / rx;
    canvasPainter.save();
    canvasPainter.clipRect(Offset.zero & size);
    canvasPainter.translate(size.width * 0.5, 0);
    canvasPainter.scale(1, scaleY);
    final shader = ui.Gradient.radial(
      Offset.zero,
      rx,
      [glow, canvas],
      [0, 0.56],
    );
    final paint = Paint()..shader = shader;
    final bottom = size.height / scaleY + 1;
    canvasPainter.drawRect(
      Rect.fromLTRB(-size.width, -1, size.width, bottom),
      paint,
    );
    canvasPainter.restore();
  }

  @override
  bool shouldRepaint(_MaterialSurfacePainter oldDelegate) =>
      oldDelegate.glow != glow || oldDelegate.canvas != canvas;
}
