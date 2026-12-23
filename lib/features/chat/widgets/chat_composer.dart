import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';

/// The message composer — input field plus the square send button.
///
/// Focus handling stays with the parent screen (continuous
/// chatting: the field keeps focus after every send, and `/`
/// focuses it from anywhere on the chat screen).
class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Sends the given text — called with the field's current text
  /// from the send button, and with the submitted value from the
  /// keyboard action.
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.spaceMd,
        AppTokens.spaceSm,
        AppTokens.spaceMd,
        AppTokens.spaceSm,
      ),
      child: Row(
        children: [
          Expanded(
            child: AppInput(
              controller: controller,
              focusNode: focusNode,
              hintText: 'Message Sky',
              textInputAction: TextInputAction.send,
              onSubmitted: onSend,
              borderRadius: AppTokens.radiusMd,
            ),
          ),
          const SizedBox(width: AppTokens.spaceSm),
          AppIconButton(
            // BMP codepoint on purpose: non-BMP MaterialIcons
            // codepoints (e.g. send_rounded, 0xf0147) render as the
            // wrong glyph on Linux desktop (flutter/flutter#132122).
            icon: Icons.send,
            tooltip: 'Send',
            borderRadius: AppTokens.radiusMd,
            onPressed: () => onSend(controller.text),
          ),
        ],
      ),
    );
  }
}
