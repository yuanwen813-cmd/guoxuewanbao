import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/placeholder/placeholder_page.dart';
import '../../registry/feature_registry.dart';

export '../../../features/category/category_page.dart';
export '../../../features/history/history_detail_page.dart';
export '../../../features/history/history_page.dart';
export '../../../features/home/home_page.dart';
export '../../../features/result/result_page.dart';

Widget buildRoutePlaceholder(String featureId) =>
    _RoutePlaceholder(featureId: featureId);

Widget buildDynamicPlaceholderPage(String featureId) =>
    _DynamicPlaceholderPage(featureId: featureId);

class _RoutePlaceholder extends ConsumerWidget {
  final String featureId;

  const _RoutePlaceholder({required this.featureId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(featureRegistryProvider).valueOrNull;
    final feature = registry?.byId(featureId);
    if (feature != null) {
      return PlaceholderPage(feature: feature);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('敬请期待')),
      body: const Center(child: Text('功能规划中')),
    );
  }
}

class _DynamicPlaceholderPage extends ConsumerWidget {
  final String featureId;

  const _DynamicPlaceholderPage({required this.featureId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(featureRegistryProvider).valueOrNull;
    final feature = registry?.byId(featureId);
    if (feature != null) {
      return PlaceholderPage(feature: feature);
    }
    return PlaceholderPage(
      feature: FeatureConfig(
        id: featureId,
        title: '未知功能',
        subtitle: '',
        categoryId: '',
        route: '',
        icon: 'auto_awesome',
        status: 'planned',
        complexity: 'simple',
        ritualType: 'none',
        engineType: 'placeholder',
        requiresBirthInfo: false,
        requiresQuestion: false,
        supportsHistory: false,
        supportsShare: false,
      ),
    );
  }
}
