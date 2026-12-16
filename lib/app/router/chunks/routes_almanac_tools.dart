import 'package:flutter/material.dart';

import '../../../domain/unified/unified_models.dart';
import '../../../features/reference_tools/batch2_engines.dart';
import '../../../features/reference_tools/generic_feature_page.dart';

export '../../../features/almanac/almanac_page.dart';

Widget buildChengGuPage() => GenericFeaturePage(
      featureId: 'chenggu',
      title: '称骨算命',
      iconName: 'balance',
      promptTemplateId: 'chenggu_interpret',
      inputFields: const [
        InputFieldConfig(
            key: 'year',
            label: '出生年份',
            type: InputFieldType.number,
            required: true,
            defaultValue: 1990,
            min: 1924,
            max: 2030),
        InputFieldConfig(
            key: 'month',
            label: '出生月份',
            type: InputFieldType.number,
            required: true,
            defaultValue: 1,
            min: 1,
            max: 12),
        InputFieldConfig(
            key: 'day',
            label: '出生日',
            type: InputFieldType.number,
            required: true,
            defaultValue: 1,
            min: 1,
            max: 31),
        InputFieldConfig(
            key: 'hour',
            label: '出生时辰',
            type: InputFieldType.number,
            required: true,
            defaultValue: 0,
            min: 0,
            max: 23),
        InputFieldConfig(
            key: 'question',
            label: '所想之事',
            type: InputFieldType.multiline,
            hint: '选填...',
            maxLength: 200,
            maxLines: 2),
      ],
      calculator: (inputs) => ChengGuEngine().calculate(
        inputs['year'] as int,
        inputs['month'] as int,
        inputs['day'] as int,
        inputs['hour'] as int,
      ),
    );

Widget buildShengXiaoPage() => GenericFeaturePage(
      featureId: 'shengxiao',
      title: '生肖运势',
      iconName: 'cruelty_free',
      promptTemplateId: 'shengxiao_interpret',
      inputFields: const [
        InputFieldConfig(
            key: 'shengxiao',
            label: '选择生肖',
            type: InputFieldType.dropdown,
            required: true,
            defaultValue: 1,
            options: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]),
        InputFieldConfig(
            key: 'question',
            label: '所想之事',
            type: InputFieldType.multiline,
            hint: '选填...',
            maxLength: 200,
            maxLines: 2),
      ],
      calculator: (inputs) =>
          ShengXiaoEngine().calculate(inputs['shengxiao'] as int),
    );

Widget buildZhouGongPage() => GenericFeaturePage(
      featureId: 'zhougong',
      title: '周公解梦',
      iconName: 'bedtime',
      promptTemplateId: 'jiemeng_interpret',
      ritualText: '输入你的梦境内容，AI会结合传统周公解梦为你解读。\n尽量描述清楚梦中的关键元素（人、物、场景）。',
      inputFields: const [
        InputFieldConfig(
            key: 'dream',
            label: '梦境描述',
            type: InputFieldType.multiline,
            required: true,
            hint: '例如：梦见自己在天上飞，突然掉进水里...',
            maxLength: 500,
            maxLines: 5),
        InputFieldConfig(
            key: 'question',
            label: '额外想问的',
            type: InputFieldType.multiline,
            hint: '选填...',
            maxLength: 200,
            maxLines: 2),
      ],
      calculator: (inputs) =>
          ZhouGongDreamEngine().calculate(inputs['dream'] as String),
    );

Widget buildJieQiPage() => GenericFeaturePage(
      featureId: 'jieqi',
      title: '节气查询',
      iconName: 'ac_unit',
      inputFields: const [
        InputFieldConfig(
            key: 'year',
            label: '年份',
            type: InputFieldType.number,
            required: true,
            defaultValue: 2026,
            min: 1900,
            max: 2100),
      ],
      calculator: (inputs) => JieQiEngine().calculate(inputs['year'] as int),
    );

Widget buildErShiBaXiuPage() => GenericFeaturePage(
      featureId: 'er_shiba_xiu',
      title: '二十八宿',
      iconName: 'nightlight_round',
      inputFields: const [],
      calculator: (_) => ErShiBaXiuEngine().calculate(),
    );

Widget buildGanZhiPage() => GenericFeaturePage(
      featureId: 'ganzhi_calendar',
      title: '干支日历',
      iconName: 'view_column',
      inputFields: const [
        InputFieldConfig(
            key: 'date',
            label: '选择日期',
            type: InputFieldType.date,
            required: true),
      ],
      calculator: (inputs) {
        final ds = inputs['date'] as String? ?? '';
        final parts = ds.split('-');
        final d = parts.length == 3
            ? DateTime(
                int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]))
            : DateTime.now();
        return GanZhiCalendarEngine().calculate(d);
      },
    );

Widget buildWuXingPage() => GenericFeaturePage(
      featureId: 'wuxing_calc',
      title: '五行计算器',
      iconName: 'blur_on',
      inputFields: const [
        InputFieldConfig(
            key: 'element',
            label: '选择五行',
            type: InputFieldType.dropdown,
            defaultValue: '木',
            options: ['木', '火', '土', '金', '水']),
      ],
      calculator: (inputs) =>
          WuXingCalculatorEngine().calculate(inputs['element'] as String?),
    );
