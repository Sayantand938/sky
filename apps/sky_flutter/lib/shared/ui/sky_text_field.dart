import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Rounded input matching the web settings API-key field.
class SkyTextField extends StatefulWidget {
  const SkyTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.obscureText = false,
    this.trailing,
    this.onSubmitted,
    this.onChanged,
    this.enabled = true,
    this.maxLines = 1,
    this.autofocus = false,
    this.semanticLabel,
    this.keyboardType,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final bool obscureText;
  final Widget? trailing;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final int maxLines;
  final bool autofocus;
  final String? semanticLabel;
  final TextInputType? keyboardType;

  @override
  State<SkyTextField> createState() => _SkyTextFieldState();
}

class _SkyTextFieldState extends State<SkyTextField> {
  late FocusNode _node;
  bool _ownsNode = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _attachNode(widget.focusNode);
  }

  void _attachNode(FocusNode? external) {
    if (external == null) {
      _node = FocusNode();
      _ownsNode = true;
    } else {
      _node = external;
      _ownsNode = false;
    }
    _node.addListener(_onFocusChange);
    _focused = _node.hasFocus;
  }

  void _detachNode() {
    _node.removeListener(_onFocusChange);
    if (_ownsNode) _node.dispose();
  }

  void _onFocusChange() {
    final focused = _node.hasFocus;
    if (focused != _focused && mounted) {
      setState(() => _focused = focused);
    }
  }

  @override
  void didUpdateWidget(SkyTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      _detachNode();
      _attachNode(widget.focusNode);
    }
  }

  @override
  void dispose() {
    _detachNode();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final textStyle = DefaultTextStyle.of(context).style.copyWith(
          color: colors.ink,
          fontSize: 14,
          height: 1.4,
        );
    final hintStyle = textStyle.copyWith(color: colors.muted);
    final borderColor = _focused ? colors.lineStrong : colors.line;
    final trailing = widget.trailing;

    final field = TextField(
      controller: widget.controller,
      focusNode: _node,
      enabled: widget.enabled,
      obscureText: widget.obscureText,
      maxLines: widget.maxLines,
      autofocus: widget.autofocus,
      keyboardType: widget.keyboardType,
      onSubmitted: widget.onSubmitted,
      onChanged: widget.onChanged,
      cursorColor: colors.ink,
      style: textStyle,
      textAlignVertical:
          widget.maxLines > 1 ? TextAlignVertical.top : TextAlignVertical.center,
      decoration: InputDecoration.collapsed(
        hintText: widget.hintText,
        hintStyle: hintStyle,
      ),
    );

    final content = Container(
      constraints: const BoxConstraints(minHeight: 44),
      height: widget.maxLines == 1 ? 44 : null,
      padding: EdgeInsets.only(left: 16, right: trailing == null ? 16 : 4),
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: widget.maxLines > 1
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Expanded(child: field),
          if (trailing != null)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: IconTheme(
                data: IconThemeData(color: colors.muted),
                child: trailing,
              ),
            ),
        ],
      ),
    );

    final wrapped = Semantics(
      label: widget.semanticLabel,
      textField: true,
      child: Material(color: Colors.transparent, child: content),
    );
    return Opacity(opacity: widget.enabled ? 1 : 0.6, child: wrapped);
  }
}
