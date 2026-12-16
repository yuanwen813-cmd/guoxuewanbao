import 'package:flutter/material.dart';

import '../../app/theme/guoxue_colors.dart';
import 'zhouyi_guide_registry.dart';
import 'zhouyi_guide_view_native.dart'
    if (dart.library.html) 'zhouyi_guide_view_web.dart';
import 'zhouyi_models.dart';

/// 周易本经 · 离线交互动画精解全屏阅读页
class ZhouyiGuidePage extends StatelessWidget {
  final ZhouyiHexagram hexagram;

  const ZhouyiGuidePage({super.key, required this.hexagram});

  @override
  Widget build(BuildContext context) {
    final registry = ZhouyiGuideRegistry.instance;
    final assetPath = registry.assetPathFor(hexagram.number);
    final webUrl = registry.webUrlFor(hexagram.number);

    return Scaffold(
      appBar: AppBar(
        title: Text('${hexagram.name} · 动画精解'),
        backgroundColor: const Color(0xFF1A1410),
        foregroundColor: GuoXueColors.ricePaper,
      ),
      backgroundColor: const Color(0xFFFAF7EF),
      body: SafeArea(
        top: false,
        child: buildZhouyiGuideView(
          hexagramNumber: hexagram.number,
          assetPath: assetPath,
          webUrl: webUrl,
        ),
      ),
    );
  }
}
