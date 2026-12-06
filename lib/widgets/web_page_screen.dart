import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'common_ui.dart';

/// Mở một trang web (mục menu có `menu_url`) ngay trong ứng dụng.
class WebPageScreen extends StatefulWidget {
  const WebPageScreen({super.key, required this.title, required this.url});

  final String title;
  final Uri url;

  @override
  State<WebPageScreen> createState() => _WebPageScreenState();
}

class _WebPageScreenState extends State<WebPageScreen> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _canGoBack = false;
  String? _error;

  static bool _isWeb(Uri uri) => uri.scheme == 'https' || uri.scheme == 'http';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) {
          final uri = Uri.tryParse(request.url);
          if (uri != null && _isWeb(uri)) return NavigationDecision.navigate;
          // mailto:, tel:, zalo:... giao cho ứng dụng tương ứng của máy.
          if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
          return NavigationDecision.prevent;
        },
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onPageStarted: (_) {
          if (mounted) setState(() => _error = null);
        },
        onPageFinished: (_) => _updateHistory(),
        onWebResourceError: (error) {
          // Lỗi ảnh/script phụ không che cả trang.
          if (!mounted || error.isForMainFrame != true) return;
          setState(() {
            _error = 'Không thể tải trang. Vui lòng kiểm tra kết nối mạng.';
            _progress = 100;
          });
        },
      ))
      ..loadRequest(widget.url);
  }

  Future<void> _updateHistory() async {
    final canGoBack = await _controller.canGoBack();
    if (mounted) setState(() => _canGoBack = canGoBack);
  }

  void _reload() {
    setState(() {
      _error = null;
      _progress = 0;
    });
    _controller.reload();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_canGoBack,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          await _controller.goBack();
          await _updateHistory();
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(widget.title),
            backgroundColor: uehTeal,
            foregroundColor: Colors.white,
            actions: [IconButton(tooltip: 'Tải lại', icon: const Icon(Icons.refresh), onPressed: _reload)],
          ),
          body: Stack(children: [
            Positioned.fill(child: WebViewWidget(controller: _controller)),
            if (_error != null)
              Positioned.fill(
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.surface,
                  child: ErrorMessage(message: _error!, retry: _reload),
                ),
              ),
            if (_progress < 100 && _error == null) LinearProgressIndicator(value: _progress / 100),
          ]),
        ),
      );
}
