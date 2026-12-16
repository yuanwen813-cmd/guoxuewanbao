import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guoxueapp/features/zhouyi/zhouyi_detail_page.dart';
import 'package:guoxueapp/features/zhouyi/zhouyi_guide_page.dart';
import 'package:guoxueapp/features/zhouyi/zhouyi_guide_registry.dart';
import 'package:guoxueapp/features/zhouyi/zhouyi_models.dart';
import 'package:guoxueapp/features/zhouyi/zhouyi_page.dart';

ZhouyiHexagram _hexagram(int number, String name, String symbol) {
  return ZhouyiHexagram(
    id: number,
    number: number,
    name: name,
    symbol: symbol,
    upperTrigram: '巽',
    lowerTrigram: '离',
    judgment: '利女贞。',
    image: '风自火出，家人。',
    plainText: '家人卦白话说明。',
    lines: const [],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    ZhouyiGuideRegistry.instance.resetForTest();
  });

  test('all 64 hexagram HTML guides are bundled, ordered, and offline self-contained',
      () {
    final htmlLinkPattern = RegExp(r'(?:href|value)="([^"]+\.html)"');
    final hexFilePattern = RegExp(r'^hex_(0[1-9]|[1-5]\d|6[0-4])\.html$');
    for (var n = 1; n <= 64; n++) {
      final padded = n.toString().padLeft(2, '0');
      final file = File('assets/zhouyi_guides/hex_$padded.html');
      expect(file.existsSync(), isTrue, reason: 'missing hex_$padded.html');
      final html = file.readAsStringSync();
      expect(html, contains('<title>第$n卦 '),
          reason: 'title mismatch in hex_$padded.html');
      expect(html, isNot(contains('<script src=')),
          reason: 'external script in hex_$padded.html');
      expect(html, isNot(contains('rel="stylesheet" href="http')),
          reason: 'external stylesheet in hex_$padded.html');
      expect(html, isNot(contains('id="scene-8"')),
          reason: 'scene-8 should be removed in hex_$padded.html');
      expect(html, isNot(contains('href="#scene-8"')),
          reason: 'scene-8 nav link should be removed in hex_$padded.html');
      expect(html, isNot(contains('class="cite"')),
          reason: 'cite superscript should be removed in hex_$padded.html');
      final links = htmlLinkPattern.allMatches(html).toList();
      expect(links.length, greaterThanOrEqualTo(66),
          reason: 'expected switcher and cross-links in hex_$padded.html');
      for (final m in links) {
        expect(hexFilePattern.hasMatch(m.group(1)!), isTrue,
            reason: 'non-hex link ${m.group(1)} in hex_$padded.html');
      }
    }
    final hex37 = File('assets/zhouyi_guides/hex_37.html').readAsStringSync();
    expect(hex37, contains('第37卦 风火家人'));
    expect(hex37, contains('<option value="hex_37.html" selected>'));
  });

  test('ZhouyiGuideRegistry discovers all 64 hexagrams from AssetManifest',
      () async {
    final registry = ZhouyiGuideRegistry.instance;
    final available = await registry.loadAvailableHexagrams();
    expect(available.length, 64);
    for (var n = 1; n <= 64; n++) {
      expect(available, contains(n));
      expect(registry.hasGuideCached(n), isTrue);
    }
    expect(registry.assetPathFor(1), 'assets/zhouyi_guides/hex_01.html');
    expect(registry.assetPathFor(37), 'assets/zhouyi_guides/hex_37.html');
    expect(registry.webUrlFor(37), 'assets/assets/zhouyi_guides/hex_37.html');
  });

  testWidgets('ZhouyiPage shows animated guide badge only for configured hexagrams',
      (tester) async {
    ZhouyiGuideRegistry.instance.setOverrideForTest({37});

    await tester.pumpWidget(const MaterialApp(home: ZhouyiPage()));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    // 搜索第 37 卦「家人」
    await tester.enterText(find.byKey(const Key('zhouyi_search_field')), '家人');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('zhouyi_guide_badge_37')), findsOneWidget);
    expect(find.text('动画精解'), findsOneWidget);

    // 搜索第 1 卦「乾」（override 未配置）
    await tester.enterText(find.byKey(const Key('zhouyi_search_field')), '乾');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('zhouyi_guide_badge_1')), findsNothing);
  });

  testWidgets('ZhouyiDetailPage shows guide entry for hexagram 37 and opens guide page',
      (tester) async {
    ZhouyiGuideRegistry.instance.setOverrideForTest({37});

    await tester.pumpWidget(
      MaterialApp(
        home: ZhouyiDetailPage(hexagram: _hexagram(37, '风火家人', '䷤')),
      ),
    );
    await tester.pumpAndSettle();

    final entry = find.byKey(const Key('zhouyi_animated_guide_37'));
    expect(entry, findsOneWidget);
    expect(find.text('沉浸动画精解'), findsOneWidget);

    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.byType(ZhouyiGuidePage), findsOneWidget);
    expect(find.text('风火家人 · 动画精解'), findsOneWidget);
  });

  testWidgets('ZhouyiDetailPage hides guide entry when hexagram has no guide',
      (tester) async {
    ZhouyiGuideRegistry.instance.setOverrideForTest({37});

    await tester.pumpWidget(
      MaterialApp(
        home: ZhouyiDetailPage(hexagram: _hexagram(1, '乾为天', '䷀')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('zhouyi_animated_guide_1')), findsNothing);
    expect(find.text('沉浸动画精解'), findsNothing);
  });
}
