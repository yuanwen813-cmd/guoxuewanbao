// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;
import 'dart:js_util' as js_util;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

final Set<String> _registeredViewTypes = <String>{};
final Map<String, ValueChanged<String>?> _titleCallbacks =
    <String, ValueChanged<String>?>{};

Widget buildZhouyiGuideView({
  required int hexagramNumber,
  required String assetPath,
  required String webUrl,
  ValueChanged<String>? onTitleChanged,
}) {
  final viewType = 'guoxue-zhouyi-guide-$hexagramNumber';
  _titleCallbacks[viewType] = onTitleChanged;

  if (_registeredViewTypes.add(viewType)) {
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
      final iframe = html.IFrameElement()
        ..src = webUrl
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.backgroundColor = '#faf7ef'
        ..allowFullscreen = true;
      iframe.onLoad.listen((_) {
        try {
          final doc = js_util.getProperty<Object?>(iframe, 'contentDocument');
          final title = doc == null
              ? null
              : js_util.getProperty<Object?>(doc, 'title');
          if (title is String && title.isNotEmpty) {
            _titleCallbacks[viewType]?.call(title);
          }
        } catch (_) {
          // Ignore cross-origin frame title read errors.
        }
      });
      return iframe;
    });
  }

  return HtmlElementView(viewType: viewType);
}
