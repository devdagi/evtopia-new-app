import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../utils/safe_url.dart';
import '../core/i18n/app_strings.dart';

/// Opens http(s) links inside the app instead of an external browser.
class InAppWebScreen extends StatefulWidget {
  const InAppWebScreen({
    super.key,
    required this.url,
    this.title,
    this.exitOnBack = false,
  });

  final String url;
  final String? title;

  /// Back closes the page at once instead of stepping back through every page
  /// visited inside it (Ecosystem apps such as Training, where tabs add history).
  final bool exitOnBack;

  @override
  State<InAppWebScreen> createState() => _InAppWebScreenState();
}

class _InAppWebScreenState extends State<InAppWebScreen> {
  late final WebViewController _controller;
  var _isLoading = true;
  var _canGoBack = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (_) async {
            if (!mounted) return;
            final canBack = await _controller.canGoBack();
            setState(() {
              _isLoading = false;
              _canGoBack = canBack;
            });
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri != null &&
                uri.scheme != 'http' &&
                uri.scheme != 'https' &&
                isAllowedUri(uri)) {
              launchAllowedUri(uri);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  Future<void> _handleBack() async {
    if (!widget.exitOnBack && await _controller.canGoBack()) {
      await _controller.goBack();
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: widget.exitOnBack || !_canGoBack,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: Icon(widget.exitOnBack ? Icons.close_rounded : Icons.arrow_back_rounded),
            tooltip: widget.exitOnBack ? 'Close'.tr : 'Back'.tr,
            onPressed: _handleBack,
          ),
          title: Text(
            widget.title?.trim().isNotEmpty == true ? widget.title!.trim() : 'Open link'.tr,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_isLoading)
              const LinearProgressIndicator(
                minHeight: 2,
                color: Color(0xFF2E7D32),
                backgroundColor: Color(0xFFE8F5E9),
              ),
          ],
        ),
      ),
    );
  }
}
