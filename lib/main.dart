import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app/app.dart';
import 'app/bootstrap.dart';
import 'app/providers/ai_providers.dart';
import 'infrastructure/secure_storage/api_key_store.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    usePathUrlStrategy();
  }

  final container = await bootstrap();

  runApp(UncontrolledProviderScope(
    container: container,
    child: const GuoXueApp(),
  ));

  // 非阻塞恢复本地保存的 API Key，避免在首帧渲染前卡住
  unawaited(() async {
    try {
      final storedKey =
          await ApiKeyStore.get().timeout(const Duration(seconds: 2));
      if (storedKey != null && storedKey.isNotEmpty) {
        container.read(apiKeyProvider.notifier).state = storedKey;
      }
    } catch (_) {
      // Web 平台存储不可用或超时时静默跳过
    }
  }());
}
