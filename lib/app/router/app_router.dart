import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/v2/ask_home_page.dart';
import '../../features/v2/home_page_v2.dart';
import '../../features/v2/main_shell.dart';
import '../../features/v2/natal_home_page.dart';
import 'chunks/routes_account_wallet.dart' deferred as account_chunk;
import 'chunks/routes_admin.dart' deferred as admin_chunk;
import 'chunks/routes_features.dart' deferred as features_chunk;
import 'deferred_route_page.dart';
import 'route_names.dart';

enum _RouteChunk {
  account,
  admin,
  features,
}

Widget _deferred(
  _RouteChunk chunk,
  Future<void> Function() loader,
  WidgetBuilder builder, {
  bool inShell = false,
}) {
  return DeferredRoutePage(
    libraryKey: chunk,
    loader: loader,
    builder: builder,
    inShell: inShell,
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      // ====== ShellRoute：底部导航栏 ======
      ShellRoute(
        builder: (context, state, child) => GuoxueMainShell(
          location: state.uri.path,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/',
            name: RouteNames.home,
            builder: (context, state) => const HomePageV2(),
          ),
          GoRoute(
            path: '/ask',
            name: RouteNames.askHome,
            builder: (context, state) => const AskHomePage(),
          ),
          GoRoute(
            path: '/natal',
            name: RouteNames.natalHome,
            builder: (context, state) => const NatalHomePage(),
          ),
          GoRoute(
            path: '/mine',
            name: RouteNames.mineHome,
            builder: (context, state) => _deferred(
              _RouteChunk.account,
              account_chunk.loadLibrary,
              (_) => account_chunk.MineHomePage(),
              inShell: true,
            ),
          ),
        ],
      ),

      // ====== v0.56 二级入口 ======
      GoRoute(
        path: '/classics',
        name: RouteNames.classics,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.ClassicsHomePage(),
        ),
      ),
      GoRoute(
        path: '/natal/reading',
        name: RouteNames.natalReading,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.NatalReadingPage(),
        ),
      ),
      GoRoute(
        path: '/natal/reading/result',
        name: RouteNames.natalReadingResult,
        builder: (context, state) {
          final extra = state.extra;
          return _deferred(
            _RouteChunk.features,
            features_chunk.loadLibrary,
            (_) => features_chunk.buildNatalResultOverviewPage(extra),
          );
        },
      ),
      GoRoute(
        path: '/natal/reading/result/section/:sectionType',
        name: RouteNames.natalResultSection,
        builder: (context, state) {
          final sectionType = state.pathParameters['sectionType'] ?? '';
          final extra = state.extra;
          return _deferred(
            _RouteChunk.features,
            features_chunk.loadLibrary,
            (_) =>
                features_chunk.buildNatalResultSectionPage(sectionType, extra),
          );
        },
      ),
      GoRoute(
        path: '/natal/profiles',
        name: RouteNames.natalProfiles,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.NatalProfilesPage(),
        ),
      ),
      GoRoute(
        path: '/natal/tieban',
        name: RouteNames.natalTieban,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildTiebanPage(),
        ),
      ),
      GoRoute(
        path: '/natal/ziwei',
        name: RouteNames.natalZiwei,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildZiweiPage(),
        ),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => _deferred(
          _RouteChunk.account,
          account_chunk.loadLibrary,
          (_) => account_chunk.LoginPage(),
        ),
      ),
      GoRoute(
        path: '/wallet',
        name: RouteNames.wallet,
        builder: (context, state) => _deferred(
          _RouteChunk.account,
          account_chunk.loadLibrary,
          (_) => account_chunk.WalletPage(),
        ),
      ),
      GoRoute(
        path: '/my-reports',
        name: 'my-reports',
        builder: (context, state) => _deferred(
          _RouteChunk.account,
          account_chunk.loadLibrary,
          (_) => account_chunk.MyReportsPage(),
        ),
      ),
      GoRoute(
        path: '/settings/account-data',
        name: RouteNames.accountData,
        builder: (context, state) => _deferred(
          _RouteChunk.account,
          account_chunk.loadLibrary,
          (_) => account_chunk.AccountDataPage(),
        ),
      ),
      GoRoute(
        path: '/download',
        name: RouteNames.apkDownload,
        builder: (context, state) => _deferred(
          _RouteChunk.account,
          account_chunk.loadLibrary,
          (_) => account_chunk.ApkDownloadPage(),
        ),
      ),
      GoRoute(
        path: '/admin',
        name: RouteNames.admin,
        builder: (context, state) => _deferred(
          _RouteChunk.admin,
          admin_chunk.loadLibrary,
          (_) => admin_chunk.AdminPage(),
        ),
      ),
      GoRoute(
        path: '/coming-soon/:featureId',
        name: RouteNames.comingSoon,
        builder: (context, state) {
          final featureId = state.pathParameters['featureId']!;
          return _deferred(
            _RouteChunk.account,
            account_chunk.loadLibrary,
            (_) => account_chunk.ComingSoonPage(featureId: featureId),
          );
        },
      ),
      GoRoute(
        path: '/experimental/:featureId',
        name: RouteNames.experimentalNotice,
        builder: (context, state) {
          final featureId = state.pathParameters['featureId']!;
          return _deferred(
            _RouteChunk.account,
            account_chunk.loadLibrary,
            (_) => account_chunk.ExperimentalNoticePage(featureId: featureId),
          );
        },
      ),

      // ====== 保留旧稳定链路 ======
      ShellRoute(
        builder: (context, state, child) => child,
        routes: [
          GoRoute(
            path: '/legacy-home',
            name: 'legacy_home',
            builder: (context, state) => _deferred(
              _RouteChunk.features,
              features_chunk.loadLibrary,
              (_) => features_chunk.HomePage(),
            ),
          ),
          GoRoute(
            path: '/history',
            name: RouteNames.history,
            builder: (context, state) => _deferred(
              _RouteChunk.features,
              features_chunk.loadLibrary,
              (_) => features_chunk.HistoryPage(),
            ),
          ),
          GoRoute(
            path: '/history/detail/:id',
            name: 'history_detail',
            builder: (context, state) {
              final recordId = state.pathParameters['id']!;
              return _deferred(
                _RouteChunk.features,
                features_chunk.loadLibrary,
                (_) => features_chunk.HistoryDetailPage(recordId: recordId),
              );
            },
          ),
          GoRoute(
            path: '/reference',
            name: RouteNames.reference,
            builder: (context, state) => _deferred(
              _RouteChunk.features,
              features_chunk.loadLibrary,
              (_) => features_chunk.AlmanacPage(),
            ),
          ),
        ],
      ),

      // ====== 8 大分类浏览页 ======
      for (final catId in _allCategoryIds)
        GoRoute(
          path: '/category/$catId',
          name: 'category_$catId',
          builder: (context, state) => _deferred(
            _RouteChunk.features,
            features_chunk.loadLibrary,
            (_) => features_chunk.CategoryPage(categoryId: catId),
          ),
        ),

      // ====== 占卜类 (Divination) ======
      GoRoute(
        path: '/recommend',
        name: RouteNames.recommend,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.RecommendPage(),
        ),
      ),
      GoRoute(
        path: '/divination/xiaoliuren',
        name: RouteNames.xiaoliuren,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.XiaoLiuRenPage(),
        ),
      ),
      GoRoute(
        path: '/divination/money',
        name: RouteNames.moneyHexagram,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.MoneyHexagramPage(),
        ),
      ),
      // 灵签类（观音/吕祖/关帝/诸葛神算 — 统一 LotDrawingPage）
      GoRoute(
        path: '/divination/zhuge',
        name: RouteNames.zhuge,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildLotPage(
            lotFile: 'zhuge_384.json',
            featureId: 'zhuge',
          ),
        ),
      ),
      GoRoute(
        path: '/divination/guanyin',
        name: RouteNames.guanyin,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildLotPage(
            lotFile: 'guanyin_100.json',
            featureId: 'guanyin',
          ),
        ),
      ),
      GoRoute(
        path: '/divination/lvzu',
        name: RouteNames.lvzu,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildLotPage(
            lotFile: 'lvzu_100.json',
            featureId: 'lvzu',
          ),
        ),
      ),
      GoRoute(
        path: '/divination/guandi',
        name: RouteNames.guandi,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildLotPage(
            lotFile: 'guandi_100.json',
            featureId: 'guandi',
          ),
        ),
      ),
      // 高岛易断 (beta)
      GoRoute(
        path: '/divination/takashima',
        name: RouteNames.takashima,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.TakashimaPage(),
        ),
      ),
      // 金钱卦 (beta)
      GoRoute(
        path: '/divination/coin_hexagram',
        name: RouteNames.coinHexagram,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.CoinHexagramPage(),
        ),
      ),
      // 小六壬 (beta)
      GoRoute(
        path: '/divination/small_liuren',
        name: RouteNames.smallLiuren,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.SmallLiurenPage(),
        ),
      ),
      // 梅花易数 (beta)
      GoRoute(
        path: '/divination/meihua',
        name: RouteNames.meihua,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.MeihuaYiPage(),
        ),
      ),
      // 蓍草/梅花高级/太乙 (planned)
      GoRoute(
        path: '/divination/yarrow',
        name: RouteNames.yarrow,
        builder: (context, state) => _placeholder('yarrow'),
      ),
      GoRoute(
        path: '/divination/plum_blossom',
        name: RouteNames.plumBlossom,
        builder: (context, state) => _placeholder('plum_blossom'),
      ),
      GoRoute(
        path: '/divination/taiyi',
        name: RouteNames.taiyi,
        builder: (context, state) => _placeholder('taiyi'),
      ),

      // ====== 命理类 (Destiny) ======
      GoRoute(
        path: '/destiny/bazi',
        name: RouteNames.bazi,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.BaziPage(),
        ),
      ),
      GoRoute(
        path: '/destiny/chenggu',
        name: RouteNames.chenggu,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildChengGuPage(),
        ),
      ),
      GoRoute(
        path: '/destiny/shengxiao',
        name: RouteNames.shengxiao,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildShengXiaoPage(),
        ),
      ),
      GoRoute(
        path: '/destiny/ziwei',
        name: RouteNames.ziwei,
        builder: (context, state) => _placeholder('ziwei'),
      ),
      GoRoute(
        path: '/destiny/qimen',
        name: RouteNames.qimen,
        builder: (context, state) => _placeholder('qimen'),
      ),
      GoRoute(
        path: '/destiny/daliuren',
        name: RouteNames.daliuren,
        builder: (context, state) => _placeholder('daliuren'),
      ),
      GoRoute(
        path: '/destiny/tieban',
        name: RouteNames.tieban,
        builder: (context, state) => _placeholder('tieban'),
      ),

      // ====== 相术类 (Physiognomy) ======
      GoRoute(
        path: '/physiognomy/mianxiang',
        name: RouteNames.mianxiang,
        builder: (context, state) => _placeholder('mianxiang'),
      ),
      GoRoute(
        path: '/physiognomy/shouxiang',
        name: RouteNames.shouxiang,
        builder: (context, state) => _placeholder('shouxiang'),
      ),
      GoRoute(
        path: '/physiognomy/guxiang',
        name: RouteNames.guxiang,
        builder: (context, state) => _placeholder('guxiang'),
      ),
      GoRoute(
        path: '/physiognomy/shengyin',
        name: RouteNames.shengyin,
        builder: (context, state) => _placeholder('shengyin'),
      ),

      // ====== 风水类 (Feng Shui) ======
      GoRoute(
        path: '/fengshui/luopan',
        name: RouteNames.luopan,
        builder: (context, state) => _placeholder('luopan'),
      ),
      GoRoute(
        path: '/fengshui/jiaju',
        name: RouteNames.jiaju,
        builder: (context, state) => _placeholder('jiaju'),
      ),
      GoRoute(
        path: '/fengshui/bangong',
        name: RouteNames.bangong,
        builder: (context, state) => _placeholder('bangong'),
      ),
      GoRoute(
        path: '/fengshui/yangzhai',
        name: RouteNames.yangzhai,
        builder: (context, state) => _placeholder('yangzhai'),
      ),
      GoRoute(
        path: '/fengshui/yinzhai',
        name: RouteNames.yinzhai,
        builder: (context, state) => _placeholder('yinzhai'),
      ),

      // ====== 择吉类 (Date Selection) ======
      GoRoute(
        path: '/date_selection/zeri',
        name: RouteNames.zeri,
        builder: (context, state) => _placeholder('zeri'),
      ),
      GoRoute(
        path: '/date_selection/jishi',
        name: RouteNames.jishi,
        builder: (context, state) => _placeholder('jishi'),
      ),
      GoRoute(
        path: '/date_selection/dongtu',
        name: RouteNames.dongtu,
        builder: (context, state) => _placeholder('dongtu'),
      ),
      GoRoute(
        path: '/date_selection/jiaqu',
        name: RouteNames.jiaqu,
        builder: (context, state) => _placeholder('jiaqu'),
      ),

      // ====== 姓名类 (Naming) ======
      GoRoute(
        path: '/naming/xingming',
        name: RouteNames.xingming,
        builder: (context, state) => _placeholder('xingming'),
      ),
      GoRoute(
        path: '/naming/gongsi',
        name: RouteNames.gongsi,
        builder: (context, state) => _placeholder('gongsi'),
      ),
      GoRoute(
        path: '/naming/baobao',
        name: RouteNames.baobao,
        builder: (context, state) => _placeholder('baobao'),
      ),
      GoRoute(
        path: '/naming/biming',
        name: RouteNames.biming,
        builder: (context, state) => _placeholder('biming'),
      ),

      // ====== 杂占类 (Misc Divination) ======
      GoRoute(
        path: '/misc/zhougong',
        name: RouteNames.zhougong,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildZhouGongPage(),
        ),
      ),
      GoRoute(
        path: '/misc/niaozhan',
        name: RouteNames.niaozhan,
        builder: (context, state) => _placeholder('niaozhan'),
      ),
      GoRoute(
        path: '/misc/zizhan',
        name: RouteNames.zizhan,
        builder: (context, state) => _placeholder('zizhan'),
      ),
      GoRoute(
        path: '/misc/shicao',
        name: RouteNames.shicao,
        builder: (context, state) => _placeholder('shicao'),
      ),

      // ====== 通书工具类 (Almanac Tools) ======
      GoRoute(
        path: '/tools/almanac',
        name: RouteNames.almanac,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.AlmanacPage(),
        ),
      ),
      GoRoute(
        path: '/reference/jieqi',
        name: RouteNames.jieqi,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildJieQiPage(),
        ),
      ),
      GoRoute(
        path: '/reference/er_shiba_xiu',
        name: RouteNames.erShiBaXiu,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildErShiBaXiuPage(),
        ),
      ),
      GoRoute(
        path: '/reference/ganzhi',
        name: RouteNames.ganzhiCalendar,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildGanZhiPage(),
        ),
      ),
      GoRoute(
        path: '/reference/wuxing',
        name: RouteNames.wuxingCalc,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.buildWuXingPage(),
        ),
      ),
      // 周易本经
      GoRoute(
        path: '/reference/zhouyi',
        name: RouteNames.zhouyiBenjing,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.ZhouyiPage(),
        ),
      ),
      GoRoute(
        path: '/reference/takashima',
        name: 'takashima_reference',
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.TakashimaReferencePage(),
        ),
      ),

      // ====== 结果详情 ======
      GoRoute(
        path: '/result/:id',
        name: RouteNames.result,
        builder: (context, state) {
          final recordId = state.pathParameters['id']!;
          return _deferred(
            _RouteChunk.features,
            features_chunk.loadLibrary,
            (_) => features_chunk.ResultPage(recordId: recordId),
          );
        },
      ),

      // ====== 每日一卦 ======
      GoRoute(
        path: '/daily_hexagram',
        name: RouteNames.dailyHexagram,
        builder: (context, state) => _deferred(
          _RouteChunk.features,
          features_chunk.loadLibrary,
          (_) => features_chunk.DailyHexagramPage(),
        ),
      ),

      // ====== 通用占位页（动态路由） ======
      GoRoute(
        path: '/placeholder/:featureId',
        name: 'placeholder',
        builder: (context, state) {
          final id = state.pathParameters['featureId']!;
          return _deferred(
            _RouteChunk.features,
            features_chunk.loadLibrary,
            (_) => features_chunk.buildDynamicPlaceholderPage(id),
          );
        },
      ),

      // ====== 设置 ======
      GoRoute(
        path: '/settings',
        name: RouteNames.settings,
        builder: (context, state) => _deferred(
          _RouteChunk.account,
          account_chunk.loadLibrary,
          (_) => account_chunk.SettingsPage(),
        ),
      ),
      GoRoute(
        path: '/settings/privacy',
        name: RouteNames.privacy,
        builder: (context, state) => _deferred(
          _RouteChunk.account,
          account_chunk.loadLibrary,
          (_) => account_chunk.PrivacyPage(),
        ),
      ),
      GoRoute(
        path: '/settings/disclaimer',
        name: RouteNames.disclaimer,
        builder: (context, state) => _deferred(
          _RouteChunk.account,
          account_chunk.loadLibrary,
          (_) => account_chunk.DisclaimerPage(),
        ),
      ),
    ],
  );
});

/// 所有 8 个分类 ID
const _allCategoryIds = [
  'daily_tools',
  'iching_divination',
  'quick_divination',
  'destiny_chart',
  'lot_drawing',
  'fengshui_compass',
  'date_selection',
  'entertainment',
];

Widget _placeholder(String featureId) {
  return _deferred(
    _RouteChunk.features,
    features_chunk.loadLibrary,
    (_) => features_chunk.buildRoutePlaceholder(featureId),
  );
}
