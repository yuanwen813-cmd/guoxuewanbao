import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guoxueapp/features/ai_reports/ai_report_product_config.dart';
import 'package:guoxueapp/features/ai_reports/ai_report_prompt_builder.dart';
import 'package:guoxueapp/features/divination/takashima/takashima_page.dart';
import 'package:guoxueapp/features/result_common/common_divination_result_page.dart';
import 'package:guoxueapp/features/wallet/wallet_store.dart';
import 'package:guoxueapp/features/zhouyi/takashima_reference_page.dart';
import 'package:guoxueapp/features/zhouyi/takashima_reference_repository.dart';
import 'package:guoxueapp/features/zhouyi/zhouyi_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('高岛易断 64 卦独立资料库完整性', () {
    late TakashimaReferenceRepository takashimaRepo;
    late ZhouyiRepository zhouyiRepo;

    setUpAll(() async {
      takashimaRepo = TakashimaReferenceRepository();
      zhouyiRepo = ZhouyiRepository();
      await Future.wait([takashimaRepo.init(), zhouyiRepo.init()]);
    });

    test('包含完整 64 卦且与周易本经卦序卦名完全一致', () {
      expect(takashimaRepo.isReady, isTrue);
      expect(takashimaRepo.count, 64);

      final summaries = <String>{};
      for (final z in zhouyiRepo.allHexagrams) {
        final t = takashimaRepo.findByNumber(z.number);
        expect(t, isNotNull, reason: '缺少第${z.number}卦 ${z.name}');
        expect(t!.name, z.name);
        expect(t.upperTrigram, z.upperTrigram);
        expect(t.lowerTrigram, z.lowerTrigram);
        expect(t.coreTheme, isNotEmpty);
        expect(t.takashimaSummary, isNotEmpty);
        expect(t.mutualInsight, isNotEmpty);
        expect(t.keyMovingHint, isNotEmpty);
        expect(t.categories.fortune, isNotEmpty);
        expect(t.categories.career, isNotEmpty);
        expect(t.categories.wealth, isNotEmpty);
        expect(t.categories.relationship, isNotEmpty);
        expect(t.readingAngle, isNotEmpty);
        expect(t.shaoyongReference, isNotEmpty);
        expect(t.shaoyongReference, isNot(contains('尚未接入')));
        expect(summaries.add(t.takashimaSummary), isTrue,
            reason: '第${z.number}卦高岛总断不应重复模板套话');
      }
    });

    test('关键代表卦的互卦/错卦/综卦核验准确', () {
      final jiaren = takashimaRepo.findByNumber(37)!;
      expect(jiaren.name, '风火家人');
      expect(jiaren.mutualNumber, 64);
      expect(jiaren.mutualName, '火水未济');
      expect(jiaren.reverseNumber, 38);
      expect(jiaren.reverseName, '火泽睽');

      final xiaoguo = takashimaRepo.findByNumber(62)!;
      expect(xiaoguo.name, '雷山小过');
      expect(xiaoguo.mutualNumber, 28);
      expect(xiaoguo.mutualName, '泽风大过');

      final qian = takashimaRepo.findByNumber(1)!;
      expect(qian.mutualNumber, 1);
      expect(qian.oppositeNumber, 2);

      final modesty = takashimaRepo.findByNumber(15)!;
      expect(modesty.mutualNumber, 40);
      expect(modesty.mutualName, '雷水解');
    });
  });

  group('高岛易断资料页与起卦结果页集成', () {
    testWidgets('资料页展示高岛独立板块并支持搜索与互卦跳转', (tester) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          const MaterialApp(home: TakashimaReferencePage()),
        );
        await rootBundle.loadString('assets/data/zhouyi_64.json');
        await rootBundle.loadString('assets/data/iching/takashima_64.json');
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const Key('takashima_search_field')), '风火家人');
      await tester.pumpAndSettle();

      expect(find.text('37. 风火家人'), findsOneWidget);
      expect(find.textContaining('互卦：火水未济'), findsOneWidget);

      await tester.tap(find.text('37. 风火家人'));
      await tester.pumpAndSettle();

      expect(find.text('高岛易断 · 风火家人'), findsOneWidget);
      expect(find.text('高岛一卦大势总断'), findsOneWidget);
      expect(find.text('互卦隐情推演'), findsOneWidget);
      expect(find.text('高岛实用分类占断参考'), findsOneWidget);
      expect(find.text('高岛单动爻关键提示'), findsOneWidget);
      expect(find.text('邵雍象数合参（非高岛原著）'), findsOneWidget);
      expect(find.textContaining('尚未接入'), findsNothing);

      // 点击跳转互卦
      final mutualBtn = find.text('查看火水未济 →');
      await tester.ensureVisible(mutualBtn);
      await tester.tap(mutualBtn);
      await tester.pumpAndSettle();
      expect(find.text('高岛易断 · 火水未济'), findsOneWidget);
    });

    testWidgets('高岛起卦结果页展示互卦与高岛断法参考', (tester) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              walletStoreProvider
                  .overrideWith((ref) => WalletStore(useServer: false)),
            ],
            child: const MaterialApp(home: TakashimaPage()),
          ),
        );
        await rootBundle.loadString('assets/data/iching/hexagrams_64.json');
        await rootBundle.loadString('assets/data/iching/yao_384.json');
        await rootBundle.loadString('assets/data/iching/takashima_64.json');
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '测试高岛起卦互卦展示');
      for (final label in [
        '第一次摇卦（得上卦）',
        '第二次摇卦（得下卦）',
        '第三次摇卦（得动爻）',
        '成卦·查看结果',
      ]) {
        final action = find.text(label);
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pumpAndSettle();
      }

      final result = tester
          .widget<CommonDivinationResultPage>(
            find.byType(CommonDivinationResultPage),
          )
          .result;
      expect(result.primaryHexagram, isNotNull);
      expect(result.mutualHexagram, isNotNull);
      expect(result.changedHexagram, isNotNull);
      expect(result.chartSections, isNotNull);
      expect(result.chartSections!.first.title, '高岛断法参考');
      expect(find.text('本卦'), findsOneWidget);
      expect(find.text('互卦'), findsOneWidget);
      expect(find.text('变卦'), findsOneWidget);
      expect(find.text('高岛断法参考'), findsOneWidget);
    });
  });

  group('高岛易断付费 AI 报告提示词区分', () {
    test('高岛易断携带高岛专属解读思路，金钱卦不受影响', () {
      final gaodao = AiReportProductCatalog.byId('gaodao_yiduan_question_full')!;
      final coin = AiReportProductCatalog.byId('coin_hexagram_question_full')!;

      final gaodaoPrompt = buildAiReportUserPrompt(
        config: gaodao,
        focus: '今年合作是否稳妥',
        sourceSummary: '风火家人',
      );
      final coinPrompt = buildAiReportUserPrompt(
        config: coin,
        focus: '今年合作是否稳妥',
        sourceSummary: '风火家人',
      );

      expect(gaodaoPrompt, contains('高岛易断法'));
      expect(gaodaoPrompt, contains('互卦察隐情'));
      expect(coinPrompt, isNot(contains('高岛易断法')));
    });
  });
}
