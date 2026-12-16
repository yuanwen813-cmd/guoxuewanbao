import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../app/theme/guoxue_colors.dart';

Widget buildZhouyiGuideView({
  required int hexagramNumber,
  required String assetPath,
  required String webUrl,
}) {
  return _NativeZhouyiGuideView(assetPath: assetPath);
}

class _NativeZhouyiGuideView extends StatefulWidget {
  final String assetPath;

  const _NativeZhouyiGuideView({required this.assetPath});

  @override
  State<_NativeZhouyiGuideView> createState() => _NativeZhouyiGuideViewState();
}

class _NativeZhouyiGuideViewState extends State<_NativeZhouyiGuideView> {
  WebViewController? _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  void _initController() {
    if (WebViewPlatform.instance == null) {
      _loading = false;
      _error = '当前运行环境不支持内置网页精解视图。';
      return;
    }

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFAF7EF))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() {
                _loading = false;
                _error = '精解内容加载失败，请返回重试。';
              });
            }
          },
          onNavigationRequest: (request) {
            final url = request.url;
            if (url.startsWith('http://') || url.startsWith('https://')) {
              _copyExternalLink(url);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );

    _controller = controller;
    controller.loadFlutterAsset(widget.assetPath).catchError((_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '未能找到该卦的离线精解资源。';
        });
      }
    });
  }

  Future<void> _copyExternalLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('文献出处链接已复制，可在系统浏览器中打开核对'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null || _controller == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error ?? '当前环境不支持离线精解视图。',
            style: const TextStyle(color: GuoXueColors.ricePaper, fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Stack(
      children: [
        WebViewWidget(controller: _controller!),
        if (_loading)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 2,
              color: GuoXueColors.gold,
              backgroundColor: Color(0xFFF3ECDC),
            ),
          ),
      ],
    );
  }
}
