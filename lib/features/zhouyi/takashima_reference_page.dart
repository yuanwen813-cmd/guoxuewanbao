import 'package:flutter/material.dart';

import '../../app/theme/guoxue_colors.dart';
import '../../app/theme/guoxue_typography.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/classical_card.dart';
import 'takashima_reference_repository.dart';
import 'zhouyi_models.dart';
import 'zhouyi_repository.dart';

class TakashimaReferencePage extends StatefulWidget {
  const TakashimaReferencePage({super.key});

  @override
  State<TakashimaReferencePage> createState() => _TakashimaReferencePageState();
}

class _TakashimaReferencePageState extends State<TakashimaReferencePage> {
  final _zhouyiRepo = ZhouyiRepository();
  final _takashimaRepo = TakashimaReferenceRepository();
  final _searchController = TextEditingController();
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await Future.wait([
      _zhouyiRepo.init(),
      _takashimaRepo.init(),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallbackLocation: '/classics'),
        title: const Text('高岛易断资料'),
        backgroundColor: const Color(0xFF1A1410),
        foregroundColor: GuoXueColors.ricePaper,
      ),
      backgroundColor: const Color(0xFF1A1410),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _buildContent(),
    );
  }

  Widget _buildContent() {
    final hexagrams = _filteredHexagrams();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: TextField(
            key: const Key('takashima_search_field'),
            controller: _searchController,
            style: const TextStyle(color: Colors.white70, fontSize: 14),
            decoration: InputDecoration(
              hintText: '搜索卦名、互卦或高岛断法关键词，例如：家人、未济、小过',
              hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
              prefixIcon:
                  const Icon(Icons.search, color: Colors.white38, size: 20),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(
                        Icons.clear,
                        size: 18,
                        color: Colors.white38,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: Colors.white.withOpacity(0.06),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
            onChanged: (value) => setState(() => _query = value.trim()),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '区别于《周易本经》原典，此处专列高岛式大势总断、互卦隐情、分类占断与单动爻提示',
              style: TextStyle(color: Colors.white54, fontSize: 11.5),
            ),
          ),
        ),
        Expanded(
          child: hexagrams.isEmpty
              ? Center(
                  child: Text(
                    '没有找到相关高岛断法资料',
                    style: GuoXueTypography.body.copyWith(
                      color: Colors.white38,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  itemCount: hexagrams.length,
                  itemBuilder: (context, index) {
                    final hexagram = hexagrams[index];
                    final ref = _takashimaRepo.findByNumber(hexagram.number);
                    return _HexagramTile(
                      hexagram: hexagram,
                      reference: ref,
                      zhouyiRepo: _zhouyiRepo,
                      takashimaRepo: _takashimaRepo,
                    );
                  },
                ),
        ),
      ],
    );
  }

  List<ZhouyiHexagram> _filteredHexagrams() {
    final keyword = _query.toLowerCase();
    if (keyword.isEmpty) return _zhouyiRepo.allHexagrams;
    return _zhouyiRepo.allHexagrams.where((hexagram) {
      final ref = _takashimaRepo.findByNumber(hexagram.number);
      return hexagram.name.toLowerCase().contains(keyword) ||
          hexagram.number.toString() == keyword ||
          hexagram.upperTrigram.toLowerCase().contains(keyword) ||
          hexagram.lowerTrigram.toLowerCase().contains(keyword) ||
          (ref?.mutualName.toLowerCase().contains(keyword) ?? false) ||
          (ref?.coreTheme.toLowerCase().contains(keyword) ?? false);
    }).toList();
  }
}

class _HexagramTile extends StatelessWidget {
  final ZhouyiHexagram hexagram;
  final TakashimaHexagramReference? reference;
  final ZhouyiRepository zhouyiRepo;
  final TakashimaReferenceRepository takashimaRepo;

  const _HexagramTile({
    required this.hexagram,
    required this.reference,
    required this.zhouyiRepo,
    required this.takashimaRepo,
  });

  @override
  Widget build(BuildContext context) {
    final subtitle = reference != null
        ? '互卦：${reference!.mutualName} · ${reference!.coreTheme}'
        : '上${hexagram.upperTrigram}下${hexagram.lowerTrigram} · 高岛式断法参考';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ClassicalCard(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TakashimaReferenceDetailPage(
                hexagram: hexagram,
                reference: reference,
                zhouyiRepo: zhouyiRepo,
                takashimaRepo: takashimaRepo,
              ),
            ),
          );
        },
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Text(hexagram.symbol, style: const TextStyle(fontSize: 28)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${hexagram.number}. ${hexagram.name}',
                    style: GuoXueTypography.body.copyWith(
                      color: GuoXueColors.inkBlack,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GuoXueTypography.caption.copyWith(
                      color: GuoXueColors.inkGray,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: GuoXueColors.inkLight),
          ],
        ),
      ),
    );
  }
}

class TakashimaReferenceDetailPage extends StatefulWidget {
  final ZhouyiHexagram hexagram;
  final TakashimaHexagramReference? reference;
  final ZhouyiRepository? zhouyiRepo;
  final TakashimaReferenceRepository? takashimaRepo;

  const TakashimaReferenceDetailPage({
    super.key,
    required this.hexagram,
    this.reference,
    this.zhouyiRepo,
    this.takashimaRepo,
  });

  @override
  State<TakashimaReferenceDetailPage> createState() =>
      _TakashimaReferenceDetailPageState();
}

class _TakashimaReferenceDetailPageState
    extends State<TakashimaReferenceDetailPage> {
  TakashimaHexagramReference? _reference;
  ZhouyiRepository? _zhouyiRepo;
  TakashimaReferenceRepository? _takashimaRepo;

  @override
  void initState() {
    super.initState();
    _reference = widget.reference;
    _zhouyiRepo = widget.zhouyiRepo;
    _takashimaRepo = widget.takashimaRepo;
    if (_reference == null) {
      _loadReference();
    }
  }

  Future<void> _loadReference() async {
    final tRepo = _takashimaRepo ?? TakashimaReferenceRepository();
    await tRepo.init();
    if (!mounted) return;
    setState(() {
      _takashimaRepo = tRepo;
      _reference = tRepo.findByNumber(widget.hexagram.number);
    });
  }

  Future<void> _openRelatedHexagram(int targetNumber) async {
    if (targetNumber == widget.hexagram.number) return;
    final zRepo = _zhouyiRepo ?? ZhouyiRepository();
    final tRepo = _takashimaRepo ?? TakashimaReferenceRepository();
    await Future.wait([zRepo.init(), tRepo.init()]);
    final nextHex = zRepo.findByNumber(targetNumber);
    if (nextHex == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TakashimaReferenceDetailPage(
          hexagram: nextHex,
          reference: tRepo.findByNumber(targetNumber),
          zhouyiRepo: zRepo,
          takashimaRepo: tRepo,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.hexagram;
    final ref = _reference;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallbackLocation: '/reference/takashima'),
        title: Text('高岛易断 · ${h.name}'),
        backgroundColor: const Color(0xFF1A1410),
        foregroundColor: GuoXueColors.ricePaper,
      ),
      backgroundColor: const Color(0xFF1A1410),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              hexagram: h,
              reference: ref,
              onTapRelated: _openRelatedHexagram,
            ),
            const SizedBox(height: 12),
            if (ref != null) ...[
              _TextSection(
                title: '高岛一卦大势总断',
                body: '${ref.takashimaSummary}\n\n取象要点：${ref.readingAngle}',
              ),
              const SizedBox(height: 10),
              _MutualSection(
                reference: ref,
                onOpenMutual: ref.mutualNumber != h.number
                    ? () => _openRelatedHexagram(ref.mutualNumber)
                    : null,
              ),
              const SizedBox(height: 10),
              _CategoriesSection(categories: ref.categories),
              const SizedBox(height: 10),
              _TextSection(
                title: '高岛单动爻关键提示',
                body: ref.keyMovingHint,
              ),
              const SizedBox(height: 10),
              _OriginalTextSection(hexagram: h),
              const SizedBox(height: 10),
              _TextSection(
                title: '邵雍象数合参（非高岛原著）',
                body:
                    '${ref.shaoyongReference}\n\n说明：邵雍（北宋）与高岛吞象（清末明治时期）分属不同时代与易学脉络，此处作为先天象数视角的补充对照。',
              ),
            ] else ...[
              _OriginalTextSection(hexagram: h),
            ],
            const SizedBox(height: 12),
            const Text(
              '以上内容为传统文化典籍与高岛断法思路整理，仅供学习与娱乐参考，不作为现实决策依据。',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white38, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final ZhouyiHexagram hexagram;
  final TakashimaHexagramReference? reference;
  final Future<void> Function(int number) onTapRelated;

  const _Header({
    required this.hexagram,
    required this.reference,
    required this.onTapRelated,
  });

  @override
  Widget build(BuildContext context) {
    return ClassicalCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(hexagram.symbol, style: const TextStyle(fontSize: 54)),
          const SizedBox(height: 6),
          Text(
            hexagram.name,
            style: GuoXueTypography.h2.copyWith(color: GuoXueColors.gold),
          ),
          const SizedBox(height: 4),
          Text(
            '第${hexagram.number}卦 · 上${hexagram.upperTrigram}下${hexagram.lowerTrigram}',
            style: GuoXueTypography.caption.copyWith(
              color: GuoXueColors.inkGray,
            ),
          ),
          if (reference != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF0A5849).withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                reference!.coreTheme,
                textAlign: TextAlign.center,
                style: GuoXueTypography.body.copyWith(
                  color: const Color(0xFF0A5849),
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _RelationChip(
                  label: '互卦：${reference!.mutualName}',
                  highlight: true,
                  onTap: reference!.mutualNumber != hexagram.number
                      ? () => onTapRelated(reference!.mutualNumber)
                      : null,
                ),
                _RelationChip(
                  label: '错卦：${reference!.oppositeName}',
                  onTap: reference!.oppositeNumber != hexagram.number
                      ? () => onTapRelated(reference!.oppositeNumber)
                      : null,
                ),
                _RelationChip(
                  label: '综卦：${reference!.reverseName}',
                  onTap: reference!.reverseNumber != hexagram.number
                      ? () => onTapRelated(reference!.reverseNumber)
                      : null,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _RelationChip extends StatelessWidget {
  final String label;
  final bool highlight;
  final VoidCallback? onTap;

  const _RelationChip({
    required this.label,
    this.highlight = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = highlight
        ? GuoXueColors.primary.withOpacity(0.1)
        : GuoXueColors.gold.withOpacity(0.14);
    final fg = highlight ? GuoXueColors.primary : GuoXueColors.inkBlack;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: highlight
                ? GuoXueColors.primary.withOpacity(0.35)
                : GuoXueColors.gold.withOpacity(0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 2),
              Icon(Icons.arrow_forward_ios, size: 10, color: fg),
            ],
          ],
        ),
      ),
    );
  }
}

class _MutualSection extends StatelessWidget {
  final TakashimaHexagramReference reference;
  final VoidCallback? onOpenMutual;

  const _MutualSection({
    required this.reference,
    required this.onOpenMutual,
  });

  @override
  Widget build(BuildContext context) {
    return ClassicalCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: _SectionTitle('互卦隐情推演')),
              if (onOpenMutual != null)
                TextButton(
                  onPressed: onOpenMutual,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    '查看${reference.mutualName} →',
                    style: const TextStyle(
                      color: GuoXueColors.primary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(color: GuoXueColors.gold),
          const SizedBox(height: 8),
          Text(
            reference.mutualInsight,
            style: GuoXueTypography.body.copyWith(
              color: GuoXueColors.inkBlack,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoriesSection extends StatelessWidget {
  final TakashimaCategoryGuidance categories;

  const _CategoriesSection({required this.categories});

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('时运总势', categories.fortune),
      ('事业营商', categories.career),
      ('财运求谋', categories.wealth),
      ('感情家宅', categories.relationship),
    ];
    return ClassicalCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle('高岛实用分类占断参考'),
          const SizedBox(height: 8),
          const Divider(color: GuoXueColors.gold),
          const SizedBox(height: 8),
          for (final item in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: GuoXueColors.primary.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: RichText(
                  text: TextSpan(
                    style: GuoXueTypography.body.copyWith(
                      color: GuoXueColors.inkBlack,
                      height: 1.55,
                    ),
                    children: [
                      TextSpan(
                        text: '【${item.$1}】',
                        style: const TextStyle(
                          color: GuoXueColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextSpan(text: item.$2),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OriginalTextSection extends StatelessWidget {
  final ZhouyiHexagram hexagram;

  const _OriginalTextSection({required this.hexagram});

  @override
  Widget build(BuildContext context) {
    return ClassicalCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle('周易原典对照（卦辞 · 象辞 · 六爻）'),
          const SizedBox(height: 8),
          const Divider(color: GuoXueColors.gold),
          const SizedBox(height: 8),
          Text(
            '卦辞：${hexagram.judgment}\n象曰：${hexagram.image}\n简释：${hexagram.plainText}',
            style: GuoXueTypography.body.copyWith(
              color: GuoXueColors.inkBlack,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 12),
          for (final yao in hexagram.lines.reversed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${yao.lineName}：${yao.displayText}（${yao.displayMeaning}）',
                style: GuoXueTypography.body.copyWith(
                  color: GuoXueColors.inkGray,
                  fontSize: 13.5,
                  height: 1.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TextSection extends StatelessWidget {
  final String title;
  final String body;

  const _TextSection({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return ClassicalCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(title),
          const SizedBox(height: 8),
          const Divider(color: GuoXueColors.gold),
          const SizedBox(height: 8),
          Text(
            body.isNotEmpty ? body : '（暂无）',
            style: GuoXueTypography.body.copyWith(
              color: GuoXueColors.inkBlack,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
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
