import 'package:flutter/rendering.dart'
    show PaintingContext, RenderBox, RenderProxyBox;
import 'package:material_ui/material_ui.dart';

/// Settings-local text box that matches the web CSS line box and baseline.
///
/// Flutter/SkParagraph quantizes line heights to whole pixels (for example
/// `12px * 1.625 = 19.5` lays out as `20px`, `15.2px * 1.5 = 22.8` as
/// `23px`). This proxy measures the child's wrapped line count, constrains
/// the box to the exact CSS line height per line, and offsets painting to the
/// CSS half-leading baseline (JetBrains Mono: ascent 1.02em, descent 0.30em).
class CssTextBox extends SingleChildRenderObjectWidget {
  const CssTextBox({
    super.key,
    required Widget child,
    required this.lineHeight,
    required this.sourceLineHeight,
    required this.fontSize,
    this.fontAscent = 1.02,
    this.fontDescent = 0.30,
  }) : super(child: child);

  /// Exact CSS line-box height per line (e.g. 19.5 or 22.8).
  final double lineHeight;

  /// Line-box height Flutter/SkParagraph quantizes the style to (e.g. 20, 23).
  final double sourceLineHeight;

  final double fontSize;
  final double fontAscent;
  final double fontDescent;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCssTextBox(
    lineHeight: lineHeight,
    sourceLineHeight: sourceLineHeight,
    fontSize: fontSize,
    fontAscent: fontAscent,
    fontDescent: fontDescent,
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderCssTextBox).updateMetrics(
      lineHeight: lineHeight,
      sourceLineHeight: sourceLineHeight,
      fontSize: fontSize,
      fontAscent: fontAscent,
      fontDescent: fontDescent,
    );
  }
}

class _RenderCssTextBox extends RenderProxyBox {
  _RenderCssTextBox({
    required this.lineHeight,
    required this.sourceLineHeight,
    required this.fontSize,
    required this.fontAscent,
    required this.fontDescent,
  });

  double lineHeight;
  double sourceLineHeight;
  double fontSize;
  double fontAscent;
  double fontDescent;

  void updateMetrics({
    required double lineHeight,
    required double sourceLineHeight,
    required double fontSize,
    required double fontAscent,
    required double fontDescent,
  }) {
    final layoutChanged =
        this.lineHeight != lineHeight ||
        this.sourceLineHeight != sourceLineHeight;
    final paintChanged =
        layoutChanged ||
        this.fontSize != fontSize ||
        this.fontAscent != fontAscent ||
        this.fontDescent != fontDescent;
    this.lineHeight = lineHeight;
    this.sourceLineHeight = sourceLineHeight;
    this.fontSize = fontSize;
    this.fontAscent = fontAscent;
    this.fontDescent = fontDescent;
    if (layoutChanged) markNeedsLayout();
    if (paintChanged) markNeedsPaint();
  }

  double get _paintShift {
    final cssBaseline =
        (lineHeight - fontSize * (fontAscent + fontDescent)) / 2 +
        fontSize * fontAscent;
    final flutterBaseline =
        lineHeight * (fontAscent / (fontAscent + fontDescent)) +
        (sourceLineHeight - lineHeight);
    return cssBaseline - flutterBaseline;
  }

  @override
  void performLayout() {
    final RenderBox? child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(
      BoxConstraints(
        minWidth: constraints.minWidth,
        maxWidth: constraints.maxWidth,
        minHeight: 0,
        maxHeight: double.infinity,
      ),
      parentUsesSize: true,
    );
    final double naturalHeight = child.size.height;
    final int lines = sourceLineHeight > 0 && naturalHeight > 0
        ? (naturalHeight / sourceLineHeight).round().clamp(1, 100000)
        : 1;
    final double desiredHeight = lines * lineHeight;
    final double height = constraints.constrainHeight(desiredHeight);
    final double width = child.size.width;
    child.layout(
      BoxConstraints.tightFor(width: width, height: height),
      parentUsesSize: true,
    );
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final RenderBox? child = this.child;
    if (child == null) return;
    context.paintChild(child, offset + Offset(0, _paintShift));
  }
}
