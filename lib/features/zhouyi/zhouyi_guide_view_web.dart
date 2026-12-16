// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

final Set<String> _registeredViewTypes = <String>{};

Widget buildZhouyiGuideView({
  required int hexagramNumber,
  required String assetPath,
  required String webUrl,
}) {
  final viewType = 'guoxue-zhouyi-guide-$hexagramNumber';
  if (_registeredViewTypes.add(viewType)) {
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
      final iframe = html.IFrameElement()
        ..src = webUrl
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.backgroundColor = '#faf7ef'
        ..allowFullscreen = true;
      return iframe;
    });
  }

  return HtmlElementView(viewType: viewType);
}
