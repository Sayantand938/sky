import 'dart:ui' show PointerDeviceKind;

// flutter_markdown_plus still reads package:flutter/material.dart's Theme.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Rich Markdown renderer for bot replies (GFM tables, task lists, code).
///
/// `flutter_markdown_plus` still imports `package:flutter/material.dart` and
/// reads its `Theme.of(context)`, so the body is wrapped in a local legacy
/// `Theme` scope; all visible styling comes from [SkyColors] tokens below.
class SkyMarkdown extends StatelessWidget {
  const SkyMarkdown(this.data, {super.key, this.style});

  final String data;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final base = (style ??
            const TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 0.93 * 16,
              height: 1.7,
            ))
        .copyWith(color: colors.ink);
    final size = base.fontSize ?? 14.88;

    TextStyle heading(double factor) => base.copyWith(
          fontSize: size * factor,
          height: 1.3,
          fontWeight: FontWeight.w600,
          letterSpacing: -(size * factor) * 0.01,
        );

    final styleSheet = MarkdownStyleSheet(
      p: base,
      pPadding: EdgeInsets.zero,
      a: base.copyWith(
        decoration: TextDecoration.underline,
        decorationColor: colors.muted,
      ),
      em: base.copyWith(fontStyle: FontStyle.italic),
      strong: base.copyWith(fontWeight: FontWeight.w600),
      del: base.copyWith(decoration: TextDecoration.lineThrough),
      code: base.copyWith(
        fontSize: size * 0.86,
        backgroundColor: colors.surface3,
      ),
      h1: heading(1.35),
      h1Padding: EdgeInsets.zero,
      h2: heading(1.2),
      h2Padding: EdgeInsets.zero,
      h3: heading(1.08),
      h3Padding: EdgeInsets.zero,
      h4: heading(1.0),
      h4Padding: EdgeInsets.zero,
      h5: heading(0.95),
      h5Padding: EdgeInsets.zero,
      h6: heading(0.9),
      h6Padding: EdgeInsets.zero,
      blockquote: base.copyWith(color: colors.muted),
      blockquotePadding: EdgeInsets.only(left: size * 0.9),
      blockquoteDecoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: colors.lineStrong, width: 2),
        ),
      ),
      codeblockPadding: EdgeInsets.symmetric(
        horizontal: size * 1.0,
        vertical: size * 0.85,
      ),
      codeblockDecoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.line),
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.line)),
      ),
      listIndent: size * 1.35,
      listBullet: base.copyWith(color: colors.muted),
      listBulletPadding: const EdgeInsets.only(right: 4),
      checkbox: base.copyWith(color: colors.muted),
      blockSpacing: size * 0.6,
      tableHead: base.copyWith(
        fontSize: size * 0.9,
        fontWeight: FontWeight.w600,
      ),
      tableBody: base.copyWith(fontSize: size * 0.9),
      tableHeadAlign: TextAlign.left,
      tableBorder: TableBorder.all(color: colors.line, width: 1),
      // Content-sized columns make wide tables scroll sideways, as on the web,
      // instead of squeezing every column into the screen.
      tableColumnWidth: const IntrinsicColumnWidth(),
      tableScrollbarThumbVisibility: true,
      tableCellsPadding: const EdgeInsets.symmetric(
        horizontal: 9.5,
        vertical: 6,
      ),
      tableHeadCellsDecoration: BoxDecoration(color: colors.surface3),
      tableCellsDecoration: const BoxDecoration(),
      tablePadding: EdgeInsets.only(bottom: size * 0.6),
    );

    return legacy.Theme(
      data: legacy.ThemeData(
        brightness: colors.isDark ? Brightness.dark : Brightness.light,
      ),
      // Flutter ignores mouse drags on scroll views by default, which leaves
      // a wide table stuck for anyone without a touchscreen or trackpad.
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: PointerDeviceKind.values.toSet(),
        ),
        child: MarkdownBody(
          data: data,
          styleSheet: styleSheet,
          selectable: false,
          fitContent: true,
        ),
      ),
    );
  }
}
