import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/lot_drawing/lot_drawing_engine.dart';
import '../../../features/lot_drawing/lot_drawing_page.dart';

export '../../../features/daily_hexagram/daily_hexagram_page.dart';
export '../../../features/divination/coin_hexagram/coin_hexagram_page.dart';
export '../../../features/divination/meihua/meihua_page.dart';
export '../../../features/divination/small_liuren/small_liuren_page.dart';
export '../../../features/divination/takashima/takashima_page.dart';
export '../../../features/money_hexagram/money_hexagram_page.dart';
export '../../../features/recommend/recommend_page.dart';
export '../../../features/xiaoliuren/xiaoliuren_page.dart';

Widget buildLotPage({
  required String lotFile,
  required String featureId,
}) {
  return _LotPage(lotFile: lotFile, featureId: featureId);
}

class _LotPage extends ConsumerStatefulWidget {
  final String lotFile;
  final String featureId;

  const _LotPage({required this.lotFile, required this.featureId});

  @override
  ConsumerState<_LotPage> createState() => _LotPageState();
}

class _LotPageState extends ConsumerState<_LotPage> {
  LotConfig? _config;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await LotConfig.load(widget.lotFile);
    if (mounted) setState(() => _config = c);
  }

  @override
  Widget build(BuildContext context) {
    if (_config == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return LotDrawingPage(lotConfig: _config!, featureId: widget.featureId);
  }
}
