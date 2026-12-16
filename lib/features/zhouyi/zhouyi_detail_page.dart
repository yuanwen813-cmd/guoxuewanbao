import 'package:flutter/material.dart';
import '../../app/theme/guoxue_colors.dart';
import '../../app/theme/guoxue_typography.dart';
import '../../shared/widgets/classical_card.dart';
import '../../shared/widgets/app_back_button.dart';
import 'zhouyi_guide_page.dart';
import 'zhouyi_guide_registry.dart';
import 'zhouyi_models.dart';

/// 周易本经卦详情页 —— 卦名/卦象/上下卦/卦辞/象辞/爻辞/白话说明/动画精解入口
class ZhouyiDetailPage extends StatefulWidget {
  final ZhouyiHexagram hexagram;
  final bool? hasGuide;

  const ZhouyiDetailPage({
    super.key,
    required this.hexagram,
    this.hasGuide,
  });

  @override
  State<ZhouyiDetailPage> createState() => _ZhouyiDetailPageState();
}

class _ZhouyiDetailPageState extends State<ZhouyiDetailPage> {
  late bool _hasGuide;

  ZhouyiHexagram get hexagram => widget.hexagram;

  @override
  void initState() {
    super.initState();
    _hasGuide = widget.hasGuide ??
        ZhouyiGuideRegistry.instance.hasGuideCached(hexagram.number);
    if (widget.hasGuide == null) {
      _loadGuideAvailability();
    }
  }

  Future<void> _loadGuideAvailability() async {
    final numbers =
        await ZhouyiGuideRegistry.instance.loadAvailableHexagrams();
    final available = numbers.contains(hexagram.number);
    if (mounted && available != _hasGuide) {
      setState(() => _hasGuide = available);
    }
  }

  void _openAnimatedGuide() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ZhouyiGuidePage(hexagram: hexagram),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallbackLocation: '/reference/zhouyi'),
        title: Text(hexagram.name),
        backgroundColor: const Color(0xFF1A1410),
        foregroundColor: GuoXueColors.ricePaper,
      ),
      backgroundColor: const Color(0xFF1A1410),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            if (_hasGuide) ...[
              const SizedBox(height: 14),
              _buildAnimatedGuideEntry(),
            ],
            const SizedBox(height: 14),
            _buildTrigrams(),
            const SizedBox(height: 14),
            _buildJudgment(),
            const SizedBox(height: 10),
            _buildImage(),
            const SizedBox(height: 16),
            _buildYaoLines(),
            const SizedBox(height: 16),
            _buildPlainText(),
          ],
        ),
      ),
    );
  }

  /// 离线交互动画精解入口卡片
  Widget _buildAnimatedGuideEntry() {
    return ClassicalCard(
      key: Key('zhouyi_animated_guide_${hexagram.number}'),
      onTap: _openAnimatedGuide,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: GuoXueColors.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: GuoXueColors.gold.withOpacity(0.45),
              ),
            ),
            child: const Icon(
              Icons.auto_stories_outlined,
              color: GuoXueColors.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '沉浸动画精解',
                      style: GuoXueTypography.body.copyWith(
                        fontWeight: FontWeight.w700,
                        color: GuoXueColors.inkBlack,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: GuoXueColors.gold.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '离线',
                        style: GuoXueTypography.caption.copyWith(
                          color: GuoXueColors.primary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '卦象动画 · 六爻演义 · 高岛易断 · 邵雍象数 · 梅花体用',
                  style: GuoXueTypography.caption.copyWith(
                    color: GuoXueColors.inkGray,
                    fontSize: 11,
                    letterSpacing: 0,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right, color: GuoXueColors.primary),
        ],
      ),
    );
  }

  /// 卦名 + 卦序 + 卦象
  Widget _buildHeader() {
    return ClassicalCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            hexagram.symbol,
            style: const TextStyle(fontSize: 56),
          ),
          const SizedBox(height: 8),
          Text(
            hexagram.name,
            style: GuoXueTypography.h2.copyWith(color: GuoXueColors.gold),
          ),
          const SizedBox(height: 4),
          Text(
            '第${hexagram.number}卦',
            style:
                GuoXueTypography.caption.copyWith(color: GuoXueColors.inkGray),
          ),
        ],
      ),
    );
  }

  /// 上卦 / 下卦
  Widget _buildTrigrams() {
    return ClassicalCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: _trigramBlock('下卦', hexagram.lowerTrigram),
          ),
          Container(
            width: 1,
            height: 40,
            color: GuoXueColors.gold.withOpacity(0.3),
          ),
          Expanded(
            child: _trigramBlock('上卦', hexagram.upperTrigram),
          ),
        ],
      ),
    );
  }

  Widget _trigramBlock(String label, String trigramName) {
    return Column(
      children: [
        Text(label,
            style: GuoXueTypography.caption
                .copyWith(color: GuoXueColors.inkLight)),
        const SizedBox(height: 4),
        Text(
          trigramName.isNotEmpty ? trigramName : '—',
          style: GuoXueTypography.body.copyWith(
            fontWeight: FontWeight.w600,
            color: GuoXueColors.inkBlack,
          ),
        ),
      ],
    );
  }

  /// 卦辞
  Widget _buildJudgment() {
    return ClassicalCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('卦辞'),
          const SizedBox(height: 8),
          const Divider(color: GuoXueColors.gold),
          const SizedBox(height: 8),
          Text(
            hexagram.judgment.isNotEmpty ? hexagram.judgment : '（暂无）',
            style: GuoXueTypography.body.copyWith(
              color: GuoXueColors.inkBlack,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  /// 象辞
  Widget _buildImage() {
    return ClassicalCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('象辞'),
          const SizedBox(height: 8),
          const Divider(color: GuoXueColors.gold),
          const SizedBox(height: 8),
          Text(
            hexagram.image.isNotEmpty ? hexagram.image : '（暂无）',
            style: GuoXueTypography.body.copyWith(
              color: GuoXueColors.inkBlack,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  /// 六爻爻辞
  Widget _buildYaoLines() {
    return ClassicalCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('六爻'),
          const SizedBox(height: 8),
          const Divider(color: GuoXueColors.gold),
          const SizedBox(height: 8),
          for (final yao in hexagram.lines.reversed) // 上爻在上
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _yaoBlock(yao),
            ),
        ],
      ),
    );
  }

  Widget _yaoBlock(ZhouyiYaoLine yao) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: GuoXueColors.primary.withOpacity(0.05),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: GuoXueColors.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  yao.lineName.isNotEmpty ? yao.lineName : '第${yao.line}爻',
                  style: GuoXueTypography.caption.copyWith(
                    color: GuoXueColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  yao.displayText,
                  style: GuoXueTypography.body.copyWith(
                    color: GuoXueColors.inkBlack,
                  ),
                ),
              ),
            ],
          ),
          if (yao.meaning.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              yao.displayMeaning,
              style: GuoXueTypography.caption.copyWith(
                color: GuoXueColors.inkGray,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 简短白话说明
  Widget _buildPlainText() {
    return ClassicalCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('白话说明'),
          const SizedBox(height: 8),
          const Divider(color: GuoXueColors.gold),
          const SizedBox(height: 8),
          Text(
            hexagram.plainText.isNotEmpty ? hexagram.plainText : '（暂无）',
            style: GuoXueTypography.body.copyWith(
              color: GuoXueColors.inkBlack,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 16,
          decoration: BoxDecoration(
            color: GuoXueColors.gold,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: GuoXueTypography.h3.copyWith(color: GuoXueColors.gold),
        ),
      ],
    );
  }
}
