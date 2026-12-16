import 'package:flutter/material.dart';

import '../../app/theme/guoxue_colors.dart';
import 'zhouyi_guide_registry.dart';
import 'zhouyi_guide_view_native.dart'
    if (dart.library.html) 'zhouyi_guide_view_web.dart';
import 'zhouyi_models.dart';

/// 周易本经 · 离线交互动画精解全屏阅读页
class ZhouyiGuidePage extends StatefulWidget {
  final ZhouyiHexagram hexagram;

  const ZhouyiGuidePage({super.key, required this.hexagram});

  @override
  State<ZhouyiGuidePage> createState() => _ZhouyiGuidePageState();
}

class _ZhouyiGuidePageState extends State<ZhouyiGuidePage> {
  late String _title = '${widget.hexagram.name} · 动画精解';

  void _handleDocumentTitle(String rawTitle) {
    final formatted = _formatTitle(rawTitle);
    if (formatted != null && mounted && formatted != _title) {
      setState(() => _title = formatted);
    }
  }

  static String? _formatTitle(String rawTitle) {
    final trimmed = rawTitle.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(r'^第\d+卦\s+([^\s·]+)').firstMatch(trimmed);
    if (match != null) {
      return '${match.group(1)} · 动画精解';
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final registry = ZhouyiGuideRegistry.instance;
    final assetPath = registry.assetPathFor(widget.hexagram.number);
    final webUrl = registry.webUrlFor(widget.hexagram.number);

    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        backgroundColor: const Color(0xFF1A1410),
        foregroundColor: GuoXueColors.ricePaper,
      ),
      backgroundColor: const Color(0xFFFAF7EF),
      body: SafeArea(
        top: false,
        child: buildZhouyiGuideView(
          hexagramNumber: widget.hexagram.number,
          assetPath: assetPath,
          webUrl: webUrl,
          onTitleChanged: _handleDocumentTitle,
        ),
      ),
    );
  }
}
