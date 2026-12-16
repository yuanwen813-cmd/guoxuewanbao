import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/guoxue_colors.dart';

/// 按需加载路由分包（Web 端由 dart2js 自动拆分为独立 .part.js 块）。
/// 同一分包加载完成后会被缓存，再次进入时同步构建，不再显示加载占位。
class DeferredRoutePage extends StatefulWidget {
  final Object libraryKey;
  final Future<void> Function() loader;
  final WidgetBuilder builder;
  final bool inShell;

  const DeferredRoutePage({
    super.key,
    required this.libraryKey,
    required this.loader,
    required this.builder,
    this.inShell = false,
  });

  static final Set<Object> _loaded = <Object>{};
  static final Map<Object, Future<void>> _inFlight = <Object, Future<void>>{};

  static Future<void> ensureLoaded(
    Object key,
    Future<void> Function() loader,
  ) {
    if (_loaded.contains(key)) return Future<void>.value();
    return _inFlight.putIfAbsent(key, () async {
      try {
        await loader();
        _loaded.add(key);
      } finally {
        _inFlight.remove(key);
      }
    });
  }

  @override
  State<DeferredRoutePage> createState() => _DeferredRoutePageState();
}

class _DeferredRoutePageState extends State<DeferredRoutePage> {
  Object? _error;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _syncState();
  }

  @override
  void didUpdateWidget(covariant DeferredRoutePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.libraryKey != widget.libraryKey) {
      _syncState();
    }
  }

  void _syncState() {
    if (DeferredRoutePage._loaded.contains(widget.libraryKey)) {
      _ready = true;
      _error = null;
      return;
    }
    _ready = false;
    _error = null;
    unawaited(_load());
  }

  Future<void> _load() async {
    final key = widget.libraryKey;
    try {
      await DeferredRoutePage.ensureLoaded(key, widget.loader);
      if (!mounted || widget.libraryKey != key) return;
      setState(() {
        _ready = true;
        _error = null;
      });
    } catch (error) {
      if (!mounted || widget.libraryKey != key) return;
      setState(() {
        _ready = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) {
      return widget.builder(context);
    }

    final content = _error == null
        ? const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: GuoXueColors.primary,
                  ),
                ),
                SizedBox(height: 12),
                Text(
                  '页面加载中...',
                  style: TextStyle(
                    fontSize: 13,
                    color: GuoXueColors.inkGray,
                  ),
                ),
              ],
            ),
          )
        : Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.wifi_off_outlined,
                    size: 36,
                    color: GuoXueColors.inkLight,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '页面资源加载失败，请检查网络后重试',
                    style: TextStyle(
                      fontSize: 14,
                      color: GuoXueColors.inkGray,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: () {
                      setState(() => _error = null);
                      unawaited(_load());
                    },
                    child: const Text('重新加载'),
                  ),
                ],
              ),
            ),
          );

    if (widget.inShell) {
      return content;
    }
    return Scaffold(
      backgroundColor: GuoXueColors.paperWhite,
      body: SafeArea(child: content),
    );
  }
}
