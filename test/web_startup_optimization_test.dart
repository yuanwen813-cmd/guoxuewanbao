import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guoxueapp/app/app.dart';
import 'package:guoxueapp/app/router/deferred_route_page.dart';
import 'package:guoxueapp/features/auth/auth_store.dart';
import 'package:guoxueapp/features/v2/home_page_v2.dart';
import 'package:guoxueapp/features/wallet/wallet_store.dart';
import 'package:guoxueapp/infrastructure/ai/prompt_registry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('web/index.html preloads critical startup assets in parallel', () {
    final index = File('web/index.html').readAsStringSync();
    expect(
      index,
      contains('<link rel="preload" href="main.dart.js" as="script"'),
    );
    expect(
      index,
      contains('<link rel="preload" href="assets/FontManifest.json" as="fetch"'),
    );
    expect(
      index,
      contains(
          '<link rel="preload" href="assets/fonts/MaterialIcons-Regular.otf" as="font"'),
    );
  });

  test('bootstrap does not block startup on PromptRegistry preloading', () {
    final bootstrap = File('lib/app/bootstrap.dart').readAsStringSync();
    expect(bootstrap, isNot(contains('PromptRegistry.instance.init()')));
    final mainDart = File('lib/main.dart').readAsStringSync();
    final runAppIdx = mainDart.indexOf('runApp(');
    final apiKeyIdx = mainDart.indexOf('ApiKeyStore.get()');
    expect(runAppIdx, greaterThan(0));
    expect(apiKeyIdx, greaterThan(runAppIdx));
  });

  test('PromptRegistry lazy-loads prompt templates on demand without init()',
      () async {
    final prompt = await PromptRegistry.instance.buildRecommendationPrompt(
      userIntent: '我想问工作变动',
    );
    expect(prompt, contains('我想问工作变动'));
    expect(prompt, contains('推荐'));
  });

  testWidgets('DeferredRoutePage recovers from load failure via retry button',
      (tester) async {
    var attempts = 0;
    final key = Object();

    await tester.pumpWidget(
      MaterialApp(
        home: DeferredRoutePage(
          libraryKey: key,
          loader: () async {
            attempts++;
            if (attempts == 1) {
              throw Exception('network glitch');
            }
          },
          builder: (_) => const Text('分包加载成功'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('页面资源加载失败，请检查网络后重试'), findsOneWidget);
    expect(find.text('重新加载'), findsOneWidget);

    await tester.tap(find.text('重新加载'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.text('分包加载成功'), findsOneWidget);
  });

  testWidgets('app opens home eagerly without waiting for deferred chunks',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStoreProvider.overrideWith(
            (ref) => AuthStore(
              initialState: const AuthState(initialized: true),
            ),
          ),
          walletStoreProvider.overrideWith(
            (ref) => WalletStore(useServer: false),
          ),
        ],
        child: const GuoXueApp(),
      ),
    );
    await tester.pump();

    expect(find.byType(HomePageV2), findsOneWidget);
  });
}
