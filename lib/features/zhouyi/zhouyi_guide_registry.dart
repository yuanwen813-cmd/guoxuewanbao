import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 周易本经离线 HTML 动画精解索引。
/// 只要将 `hex_01.html` ~ `hex_64.html` 放入 `assets/zhouyi_guides/`，
/// 运行时会自动通过 AssetManifest 发现，无需改代码。
class ZhouyiGuideRegistry {
  ZhouyiGuideRegistry._();

  static final ZhouyiGuideRegistry instance = ZhouyiGuideRegistry._();

  static final RegExp _assetPattern =
      RegExp(r'^assets/zhouyi_guides/hex_(\d{2})\.html$');

  Set<int>? _cachedNumbers;
  Future<Set<int>>? _inFlight;
  Set<int>? _testOverride;

  /// 返回已内置动画精解的卦序号集合（1..64）。
  Future<Set<int>> loadAvailableHexagrams() {
    if (_testOverride != null) return Future.value(_testOverride!);
    if (_cachedNumbers != null) return Future.value(_cachedNumbers!);
    return _inFlight ??= _discover().whenComplete(() => _inFlight = null);
  }

  /// 同步读取已缓存的检查结果（未初始化前返回 false）。
  bool hasGuideCached(int hexagramNumber) {
    final numbers = _testOverride ?? _cachedNumbers;
    return numbers?.contains(hexagramNumber) ?? false;
  }

  String assetPathFor(int hexagramNumber) {
    final padded = hexagramNumber.toString().padLeft(2, '0');
    return 'assets/zhouyi_guides/hex_$padded.html';
  }

  /// Web 构建中 Flutter Asset 位于 `assets/<assetPath>`。
  String webUrlFor(int hexagramNumber) {
    return 'assets/${assetPathFor(hexagramNumber)}';
  }

  Future<Set<int>> _discover() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final found = <int>{};
      for (final asset in manifest.listAssets()) {
        final match = _assetPattern.firstMatch(asset);
        if (match == null) continue;
        final number = int.tryParse(match.group(1)!);
        if (number != null && number >= 1 && number <= 64) {
          found.add(number);
        }
      }
      _cachedNumbers = Set<int>.unmodifiable(found);
      return _cachedNumbers!;
    } catch (_) {
      return const <int>{};
    }
  }

  @visibleForTesting
  void resetForTest() {
    _cachedNumbers = null;
    _inFlight = null;
    _testOverride = null;
  }

  @visibleForTesting
  void setOverrideForTest(Set<int>? numbers) {
    _testOverride = numbers == null ? null : Set<int>.unmodifiable(numbers);
  }
}
