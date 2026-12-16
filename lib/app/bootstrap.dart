import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../infrastructure/database/app_database_bootstrap.dart'
    if (dart.library.html) '../infrastructure/database/app_database_bootstrap_web.dart';
import '../infrastructure/secure_storage/secure_storage_service.dart';

/// 初始化所有基础设施服务，返回预配置的 ProviderContainer。
/// Web 端避免阻塞首屏渲染：数据库在 Web 上不启用，提示词模板按需懒加载。
Future<ProviderContainer> bootstrap() async {
  if (!kIsWeb) {
    try {
      await SecureStorageService.instance.init();
    } catch (e) {
      debugPrint('[Bootstrap] SecureStorage init failed: $e');
    }

    try {
      await initPlatformDatabase();
    } catch (e) {
      debugPrint('[Bootstrap] Database init failed: $e');
    }
  }

  return ProviderContainer();
}
