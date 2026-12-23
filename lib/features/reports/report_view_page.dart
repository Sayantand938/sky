import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// In-app report viewer — the Android path for opening the HTML
/// reports Sky sends in chat (desktop opens them in the default
/// browser via xdg-open instead; see app.dart's report opener).
///
/// The HTML is read by the caller and passed as a string, so the
/// WebView never touches the filesystem (no file:// origin, no
/// FileProvider). Reports are sanitized on write (no scripts) and
/// JavaScript stays disabled here as defense in depth — the style
/// guidance produces self-contained HTML with inline SVG charts,
/// which renders fine without JS.
///
/// Structural Material only (Scaffold/AppBar) — AGENTS.md rule 5.
class ReportViewPage extends StatefulWidget {
  const ReportViewPage({
    required this.title,
    required this.html,
    super.key,
  });

  /// The report filename, shown in the app bar.
  final String title;

  /// The sanitized report HTML, loaded via loadHtmlString.
  final String html;

  @override
  State<ReportViewPage> createState() => _ReportViewPageState();
}

class _ReportViewPageState extends State<ReportViewPage> {
  late final WebViewController _controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.disabled)
    ..setBackgroundColor(const Color(0x00000000))
    ..loadHtmlString(widget.html);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: WebViewWidget(controller: _controller),
    );
  }
}
