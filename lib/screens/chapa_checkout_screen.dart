import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/constants/api_constants.dart';
import '../utils/safe_url.dart';

/// Chapa's payment page inside the app. Pops `true` when Chapa sends the reader back
/// (payment finished on Chapa's side), `false` when the reader closes it.
class ChapaCheckoutScreen extends StatefulWidget {
  const ChapaCheckoutScreen({super.key, required this.checkoutUrl});

  final String checkoutUrl;

  @override
  State<ChapaCheckoutScreen> createState() => _ChapaCheckoutScreenState();
}

class _ChapaCheckoutScreenState extends State<ChapaCheckoutScreen> {
  late final WebViewController _controller;
  var _loading = true;
  var _done = false;

  bool _isReturn(String url) => Uri.tryParse(url)?.path.endsWith(ApiConstants.articlePaymentReturnPath) ?? false;

  void _finish(bool returned) {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(returned);
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            if (_isReturn(url)) return _finish(true);
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onNavigationRequest: (request) {
            if (_isReturn(request.url)) {
              _finish(true);
              return NavigationDecision.prevent;
            }
            final uri = Uri.tryParse(request.url);
            // Wallet apps (telebirr, CBE Birr…) open outside the web page.
            if (uri != null && uri.scheme != 'http' && uri.scheme != 'https') {
              if (isAllowedUri(uri)) launchAllowedUri(uri);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.checkoutUrl));
  }

  Future<void> _close() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave payment?'),
        content: const Text('If you already paid, we will check it when you close this page.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
        ],
      ),
    );
    if (leave == true) _finish(false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(icon: const Icon(Icons.close_rounded), tooltip: 'Close', onPressed: _close),
          title: const Text('Pay with Chapa'),
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
          ],
        ),
      ),
    );
  }
}
