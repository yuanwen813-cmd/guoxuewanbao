import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

/// 高岛易断分类占断参考（时运 / 事业营商 / 财运求谋 / 感情家宅）
class TakashimaCategoryGuidance {
  final String fortune;
  final String career;
  final String wealth;
  final String relationship;

  const TakashimaCategoryGuidance({
    required this.fortune,
    required this.career,
    required this.wealth,
    required this.relationship,
  });

  factory TakashimaCategoryGuidance.fromJson(Map<String, dynamic> json) {
    return TakashimaCategoryGuidance(
      fortune: (json['fortune'] as String? ?? '').trim(),
      career: (json['career'] as String? ?? '').trim(),
      wealth: (json['wealth'] as String? ?? '').trim(),
      relationship: (json['relationship'] as String? ?? '').trim(),
    );
  }
}

/// 高岛易断单卦独立资料模型（与周易本经原典分离）
class TakashimaHexagramReference {
  final int number;
  final String name;
  final String symbol;
  final String upperTrigram;
  final String lowerTrigram;
  final int mutualNumber;
  final String mutualName;
  final String mutualSymbol;
  final int oppositeNumber;
  final String oppositeName;
  final int reverseNumber;
  final String reverseName;
  final String coreTheme;
  final String takashimaSummary;
  final String mutualInsight;
  final String keyMovingHint;
  final TakashimaCategoryGuidance categories;
  final String readingAngle;
  final String shaoyongReference;

  const TakashimaHexagramReference({
    required this.number,
    required this.name,
    required this.symbol,
    required this.upperTrigram,
    required this.lowerTrigram,
    required this.mutualNumber,
    required this.mutualName,
    required this.mutualSymbol,
    required this.oppositeNumber,
    required this.oppositeName,
    required this.reverseNumber,
    required this.reverseName,
    required this.coreTheme,
    required this.takashimaSummary,
    required this.mutualInsight,
    required this.keyMovingHint,
    required this.categories,
    required this.readingAngle,
    required this.shaoyongReference,
  });

  factory TakashimaHexagramReference.fromJson(Map<String, dynamic> json) {
    return TakashimaHexagramReference(
      number: (json['number'] as num).toInt(),
      name: (json['name'] as String? ?? '').trim(),
      symbol: (json['symbol'] as String? ?? '').trim(),
      upperTrigram: (json['upperTrigram'] as String? ?? '').trim(),
      lowerTrigram: (json['lowerTrigram'] as String? ?? '').trim(),
      mutualNumber: (json['mutualNumber'] as num).toInt(),
      mutualName: (json['mutualName'] as String? ?? '').trim(),
      mutualSymbol: (json['mutualSymbol'] as String? ?? '').trim(),
      oppositeNumber: (json['oppositeNumber'] as num).toInt(),
      oppositeName: (json['oppositeName'] as String? ?? '').trim(),
      reverseNumber: (json['reverseNumber'] as num).toInt(),
      reverseName: (json['reverseName'] as String? ?? '').trim(),
      coreTheme: (json['coreTheme'] as String? ?? '').trim(),
      takashimaSummary: (json['takashimaSummary'] as String? ?? '').trim(),
      mutualInsight: (json['mutualInsight'] as String? ?? '').trim(),
      keyMovingHint: (json['keyMovingHint'] as String? ?? '').trim(),
      categories: TakashimaCategoryGuidance.fromJson(
        json['categories'] as Map<String, dynamic>? ?? const {},
      ),
      readingAngle: (json['readingAngle'] as String? ?? '').trim(),
      shaoyongReference: (json['shaoyongReference'] as String? ?? '').trim(),
    );
  }
}

/// 高岛易断 64 卦资料仓库 — 从 assets/data/iching/takashima_64.json 加载
class TakashimaReferenceRepository {
  List<TakashimaHexagramReference>? _items;
  Map<int, TakashimaHexagramReference>? _byNumber;

  Future<void> init() async {
    if (_items != null) return;
    final jsonStr =
        await rootBundle.loadString('assets/data/iching/takashima_64.json');
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    final list = decoded['hexagrams'] as List;
    _items = list
        .map((e) =>
            TakashimaHexagramReference.fromJson(e as Map<String, dynamic>))
        .toList();
    _byNumber = {for (final item in _items!) item.number: item};
  }

  List<TakashimaHexagramReference> get all =>
      _items == null ? const [] : List.unmodifiable(_items!);

  TakashimaHexagramReference? findByNumber(int number) => _byNumber?[number];

  bool get isReady => _items != null && _items!.length == 64;

  int get count => _items?.length ?? 0;
}
