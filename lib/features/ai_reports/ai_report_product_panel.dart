import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../app/theme/guoxue_colors.dart';
import '../../app/theme/guoxue_typography.dart';
import '../../domain/common/common_result_models.dart';
import '../auth/auth_store.dart';
import '../account/user_data_api.dart';
import '../wallet/server_wallet_api.dart';
import '../wallet/wallet_store.dart';
import 'ai_report_product_config.dart';
import 'ai_report_prompt_builder.dart';
import 'ai_report_content.dart';
import 'ai_report_followup_section.dart';

class AiReportProductPanel extends ConsumerStatefulWidget {
  final String featureKey;
  final String? sourceSummary;
  final String? sourceJson;
  final String? initialFocus;
  final List<AiReportSnapshot> initialReports;
  final ValueChanged<AiReportSnapshot>? onReportGenerated;
  final ServerWalletApi? api;

  const AiReportProductPanel({
    super.key,
    required this.featureKey,
    this.sourceSummary,
    this.sourceJson,
    this.initialFocus,
    this.initialReports = const [],
    this.onReportGenerated,
    this.api,
  });

  @override
  ConsumerState<AiReportProductPanel> createState() =>
      _AiReportProductPanelState();
}

class _AiReportProductPanelState extends ConsumerState<AiReportProductPanel> {
  final _focusController = TextEditingController();
  final _focusNode = FocusNode();
  final Map<String, String> _answers = {};
  final Map<String, String> _errors = {};
  final Map<String, String> _reportIds = {};
  final Map<String, String> _pendingReportIds = {};
  final Map<String, String> _pendingFocus = {};
  final Map<String, String> _feedback = {};
  final Map<String, AiReportProductConfig> _savedConfigs = {};
  final Map<String, AiReportProductConfig> _pendingConfigs = {};
  final Map<String, Map<String, String>> _requestIds = {};
  final Set<String> _legacyEmptyResponseProducts = {};
  Timer? _reportPoll;
  String? _loadingProductId;
  String? _visibleUserId;
  bool _restoringDaily = false;
  bool _dailyReadFailed = false;
  int _dailyReadGeneration = 0;

  ServerWalletApi get _api =>
      widget.api ??
      ServerWalletApi(
          tokenProvider: () async => ref.read(authStoreProvider).token);

  @override
  void initState() {
    super.initState();
    _visibleUserId = ref.read(authStoreProvider).user?.id;
    _applyInitialFocus();
    _applyInitialReports();
    unawaited(_restoreDailyReport());
    unawaited(_recoverLegacyEmptyResponses());
    _reportPoll = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_pendingReportIds.isNotEmpty) unawaited(_refreshPendingReports());
    });
  }

  @override
  void didUpdateWidget(covariant AiReportProductPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFocus != widget.initialFocus &&
        _focusController.text.trim().isEmpty) {
      _applyInitialFocus();
    }
    if (oldWidget.initialReports != widget.initialReports) {
      _applyInitialReports();
      unawaited(_recoverLegacyEmptyResponses());
    }
  }

  @override
  void dispose() {
    _reportPoll?.cancel();
    _focusController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _refreshPendingReports() async {
    final userId = ref.read(authStoreProvider).user?.id;
    final api = _api;
    for (final entry in Map<String, String>.from(_pendingReportIds).entries) {
      try {
        final report = await api.fetchAiReportDetail(entry.value);
        if (!mounted ||
            ref.read(authStoreProvider).user?.id != userId ||
            _pendingReportIds[entry.key] != entry.value) continue;
        if (report.status == 'generating') continue;
        final focus = _pendingFocus.remove(entry.key) ?? _defaultDestinyFocus;
        setState(() {
          _pendingReportIds.remove(entry.key);
          if (report.status == 'completed' &&
              report.resultText?.trim().isNotEmpty == true) {
            _answers[entry.key] = report.resultText!.trim();
            _reportIds[entry.key] = report.id;
          } else {
            if (report.status == 'refunded' || report.status == 'failed') {
              _requestIds.remove(entry.key);
            }
            _errors[entry.key] = report.status == 'refunded'
                ? '本次解析未完成，${formatPointsCenti(report.priceCents)}已自动退回。你可以重新解析。'
                : '报告未生成，请稍后重试。';
          }
        });
        if (report.status == 'completed' &&
            report.resultText?.trim().isNotEmpty == true) {
          final config = _pendingConfigs.remove(entry.key) ??
              AiReportProductCatalog.forFeature(widget.featureKey).first;
          widget.onReportGenerated?.call(AiReportSnapshot(
            productId: config.id,
            featureKey: config.featureKey,
            title: config.buttonTitle,
            reportType: config.reportType,
            priceLabel: config.priceLabel,
            text: report.resultText!.trim(),
            model: '',
            reportId: report.id,
            focus: focus,
            createdAt: DateTime.now(),
          ));
        }
        if (report.status == 'refunded') {
          await ref.read(walletStoreProvider.notifier).syncFromServer();
        }
      } catch (_) {
        // Keep the pending report ID so the next poll can retry safely.
      }
    }
  }

  Future<void> _restoreDailyReport() async {
    if (widget.featureKey != AiReportFeatureKeys.dailyHexagram) return;
    final userId = ref.read(authStoreProvider).user?.id;
    if (userId == null) return;
    final generation = ++_dailyReadGeneration;
    _restoringDaily = true;
    _dailyReadFailed = false;
    try {
      final report = await _api.fetchTodayDailyReport();
      if (!mounted ||
          generation != _dailyReadGeneration ||
          ref.read(authStoreProvider).user?.id != userId) return;
      if (report == null) return;
      final config =
          AiReportProductCatalog.forFeature(widget.featureKey).single;
      setState(() {
        if (report.status == 'completed' &&
            report.resultText?.isNotEmpty == true) {
          _answers[config.id] = report.resultText!;
          _reportIds[config.id] = report.id;
        } else if (report.status == 'generating') {
          _pendingReportIds[config.id] = report.id;
          _pendingConfigs[config.id] = config;
          _pendingFocus[config.id] = widget.initialFocus ?? '';
        }
      });
      if (report.status == 'completed' &&
          report.resultText?.isNotEmpty == true) {
        widget.onReportGenerated?.call(AiReportSnapshot(
          productId: config.id,
          featureKey: config.featureKey,
          title: config.buttonTitle,
          reportType: config.reportType,
          priceLabel: config.priceLabel,
          text: report.resultText!,
          reportId: report.id,
          createdAt: report.createdAt ?? DateTime.now(),
        ));
      }
    } catch (_) {
      if (mounted &&
          generation == _dailyReadGeneration &&
          ref.read(authStoreProvider).user?.id == userId) {
        _dailyReadFailed = true;
      }
    } finally {
      if (mounted &&
          generation == _dailyReadGeneration &&
          ref.read(authStoreProvider).user?.id == userId) {
        setState(() => _restoringDaily = false);
      }
    }
  }

  void _applyInitialFocus() {
    final focus = widget.initialFocus?.trim();
    if (focus != null && focus.isNotEmpty) {
      _focusController.text = focus;
    }
  }

  void _applyInitialReports() {
    _legacyEmptyResponseProducts.clear();
    final configs = AiReportProductCatalog.forFeature(widget.featureKey);
    if (configs.isEmpty) return;
    final current = configs.single;
    for (final report in widget.initialReports) {
      if (report.featureKey.isNotEmpty &&
          report.featureKey != widget.featureKey) {
        continue;
      }
      final text = report.text.trim();
      if (_isEmptyResponsePlaceholder(text)) {
        _legacyEmptyResponseProducts.add(current.id);
        _errors[current.id] = '上一次 AI 未返回有效内容，正在核对积分退回。';
        continue;
      }
      if (report.productId.isNotEmpty && text.isNotEmpty) {
        _savedConfigs[report.productId] = AiReportProductConfig(
          id: report.productId,
          featureKey: current.featureKey,
          featureName: current.featureName,
          reportType: report.reportType,
          buttonTitle: report.title.isEmpty ? '已保存的 AI 解析' : report.title,
          priceLabel: report.priceLabel,
          buttonSubtitle: '已保存，可免费复看',
        );
        _answers.putIfAbsent(report.productId, () => text);
        if (report.reportId?.trim().isNotEmpty == true) {
          _reportIds.putIfAbsent(report.productId, () => report.reportId!);
        }
      }
    }
  }

  bool _isEmptyResponsePlaceholder(String text) {
    return text == 'AI 服务未返回内容。' || text == 'AI 服务未返回内容';
  }

  Future<void> _recoverLegacyEmptyResponses() async {
    if (_legacyEmptyResponseProducts.isEmpty) return;

    final products = Set<String>.from(_legacyEmptyResponseProducts);
    try {
      await ref.read(walletStoreProvider.notifier).syncFromServer();
      if (!mounted) return;
      setState(() {
        for (final productId in products) {
          _errors[productId] = '上一次 AI 未返回有效内容，费用已自动退回。你可以重新解析。';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        for (final productId in products) {
          _errors[productId] = ref.read(authStoreProvider).isAuthenticated
              ? '上一次 AI 未返回有效内容，请在积分流水核对退回记录后重新解析。'
              : '上一次 AI 未返回有效内容，请登录后核对积分退回并重新解析。';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authStoreProvider, (_, next) {
      if (_visibleUserId == next.user?.id) return;
      setState(() {
        _visibleUserId = next.user?.id;
        _answers.clear();
        _errors.clear();
        _reportIds.clear();
        _pendingReportIds.clear();
        _pendingConfigs.clear();
        _requestIds.clear();
        _pendingFocus.clear();
        _feedback.clear();
        _savedConfigs.clear();
        _legacyEmptyResponseProducts.clear();
        _loadingProductId = null;
        _dailyReadGeneration++;
        _restoringDaily = false;
        _dailyReadFailed = false;
      });
      unawaited(_restoreDailyReport());
    });
    final configs = AiReportProductCatalog.forFeature(widget.featureKey);
    if (configs.isEmpty) return const SizedBox.shrink();
    final savedConfigs = {
      for (final config in configs) config.id: config,
      ..._savedConfigs,
    }
        .values
        .where((config) => _answers[config.id]?.isNotEmpty == true)
        .toList();
    final visibleConfigs = savedConfigs.isEmpty ? configs : savedConfigs;
    final wallet = ref.watch(walletStoreProvider);
    final focusOptional = _focusOptional;

    return Container(
      key: Key('ai_report_panel_${widget.featureKey}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GuoXueColors.ricePaper,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GuoXueColors.gold.withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome,
                color: GuoXueColors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AI 白话解读',
                  style: GuoXueTypography.body.copyWith(
                    color: GuoXueColors.inkBlack,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            focusOptional ? '想重点了解的方向可留空，默认解读整体命盘。' : '所问事项将与卦象和原始起卦时间一起提交。',
            style: GuoXueTypography.caption.copyWith(
              color: GuoXueColors.inkGray,
              letterSpacing: 0,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: GuoXueColors.primary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: GuoXueColors.primary.withOpacity(0.12)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '积分余额：${formatPointsCenti(wallet.balanceCents)}',
                    key: const Key('ai_report_wallet_balance'),
                    style: GuoXueTypography.caption.copyWith(
                      color: GuoXueColors.inkGray,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => context.push('/wallet'),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('充值'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: Key('ai_report_focus_${widget.featureKey}'),
            controller: _focusController,
            focusNode: _focusNode,
            minLines: 2,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: focusOptional ? '想重点了解的方向（可选）' : '想重点了解的事项',
              hintText: focusOptional
                  ? '可选，例如：事业、财运、婚恋、健康、近三年趋势。不填写则生成整体命盘详解。'
                  : '例如：合作趋势、事业选择、关系相处、今年节奏',
            ),
          ),
          const SizedBox(height: 12),
          if (_restoringDaily) const LinearProgressIndicator(),
          if (_dailyReadFailed)
            TextButton.icon(
              onPressed: () {
                setState(() => _restoringDaily = true);
                _restoreDailyReport();
              },
              icon: const Icon(Icons.refresh),
              label: const Text('今日报告读取失败，点击重新读取'),
            ),
          for (final config in visibleConfigs)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _AiReportProductTile(
                config: config,
                loading: _loadingProductId == config.id,
                busy: _loadingProductId != null ||
                    _pendingReportIds.isNotEmpty ||
                    _restoringDaily ||
                    _dailyReadFailed,
                answer: _answers[config.id],
                error: _errors[config.id],
                reportId: _reportIds[config.id],
                pending: _pendingReportIds.containsKey(config.id),
                feedback: _feedback[config.id],
                onGenerate: () => _generateReport(config),
                onOpenReports: () => context.push('/my-reports'),
                onFeedback: (rating) => _submitFeedback(config.id, rating),
                followupApi: _visibleUserId == null ? null : _api,
                onEditQuestion: () {
                  _focusNode.requestFocus();
                  final target = _focusNode.context;
                  if (target != null) {
                    Scrollable.ensureVisible(target,
                        duration: const Duration(milliseconds: 200));
                  }
                },
              ),
            ),
          const SizedBox(height: 2),
          const _NoticeText(
            '积分由服务端管理。AI 调用失败会自动退回本次消耗的积分。',
          ),
          const SizedBox(height: 8),
          _NoticeText(AiReportProductCatalog.reportFooterCopy),
        ],
      ),
    );
  }

  Future<void> _generateReport(AiReportProductConfig config) async {
    if (_loadingProductId != null ||
        _restoringDaily ||
        _dailyReadFailed ||
        _pendingReportIds.isNotEmpty ||
        _answers.values.any((text) => text.isNotEmpty)) {
      return;
    }
    final auth = ref.read(authStoreProvider);
    if (!auth.isAuthenticated) {
      setState(() {
        _errors[config.id] = '请先登录后再生成 AI 报告。';
      });
      context.push('/login');
      return;
    }
    final userId = auth.user!.id;

    if (!config.enabled) {
      setState(() {
        _errors[config.id] = config.disabledReason ?? '该报告暂未开放。';
      });
      return;
    }

    final rawFocus = _focusController.text.trim();
    if (rawFocus.isEmpty && !_focusOptional) {
      setState(() {
        _errors[config.id] = '请先输入想重点了解的事项。';
        _answers.remove(config.id);
      });
      return;
    }
    final focus = rawFocus.isEmpty ? _defaultDestinyFocus : rawFocus;
    final userPrompt = _buildUserPrompt(config, focus);
    final requestSnapshot = jsonEncode([userId, userPrompt, widget.sourceJson]);

    setState(() {
      _loadingProductId = config.id;
      _errors.remove(config.id);
      _answers.remove(config.id);
    });

    try {
      final result =
          await ref.read(walletStoreProvider.notifier).generateAiReport(
                productId: config.id,
                featureKey: config.featureKey,
                title: config.buttonTitle,
                systemPrompt: '',
                userPrompt: userPrompt,
                temperature: 0.45,
                expectedPointsCenti: config.priceCents,
                requestId: _requestIds
                    .putIfAbsent(config.id, () => {})
                    .putIfAbsent(requestSnapshot, () => const Uuid().v4()),
                sourceJson: widget.sourceJson,
              );
      if (!mounted || ref.read(authStoreProvider).user?.id != userId) return;
      if (result.pending) {
        setState(() {
          if (result.reportId != null) {
            _pendingReportIds[config.id] = result.reportId!;
            _pendingFocus[config.id] = focus;
            _pendingConfigs[config.id] = config;
          }
        });
        if (!result.alreadyPending) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                '本次解析消耗 ${formatPointsCenti(config.priceCents)}，剩余 ${formatPointsCenti(ref.read(walletStoreProvider).balanceCents)}。报告正在生成。'),
          ));
        }
        return;
      }
      final answer = result.answer.trim();
      if (answer.isEmpty) {
        try {
          await ref.read(walletStoreProvider.notifier).syncFromServer();
        } catch (_) {
          // The server is responsible for the refund; preserve a retry path
          // even when the balance refresh is temporarily unavailable.
        }
        if (!mounted || ref.read(authStoreProvider).user?.id != userId) return;
        setState(() {
          _answers.remove(config.id);
          _errors[config.id] = 'AI 未返回有效内容，请在积分流水核对退回记录后重新解析。';
        });
        return;
      }
      setState(() {
        _answers[config.id] = answer;
        if (result.reportId?.trim().isNotEmpty == true) {
          _reportIds[config.id] = result.reportId!;
        }
      });
      widget.onReportGenerated?.call(
        AiReportSnapshot(
          productId: config.id,
          featureKey: config.featureKey,
          title: config.buttonTitle,
          reportType: config.reportType,
          priceLabel: config.priceLabel,
          text: _answers[config.id]!,
          model: result.model,
          reportId: result.reportId,
          focus: focus,
          createdAt: DateTime.now(),
        ),
      );
      if (!result.alreadyPending) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              '本次解析消耗 ${formatPointsCenti(config.priceCents)}，剩余 ${formatPointsCenti(ref.read(walletStoreProvider).balanceCents)}'),
        ));
      }
    } on ServerWalletException catch (error) {
      if (!mounted || ref.read(authStoreProvider).user?.id != userId) return;
      if (error.wallet != null) {
        await ref
            .read(walletStoreProvider.notifier)
            .replaceFromServer(error.wallet!);
      }
      if (error.refunded ||
          error.statusCode == 402 ||
          error.statusCode == 409) {
        _requestIds[config.id]?.remove(requestSnapshot);
      }
      if (!mounted || ref.read(authStoreProvider).user?.id != userId) return;
      setState(() {
        _errors[config.id] = error.statusCode == 402
            ? '${error.message}。请先充值后再生成。'
            : error.message;
      });
    } catch (_) {
      if (!mounted || ref.read(authStoreProvider).user?.id != userId) return;
      setState(() => _errors[config.id] = 'AI 报告生成失败，请稍后再试。');
    } finally {
      if (mounted && ref.read(authStoreProvider).user?.id == userId) {
        setState(() => _loadingProductId = null);
      }
    }
  }

  Future<void> _submitFeedback(String productId, String rating) async {
    final auth = ref.read(authStoreProvider);
    final reportId = _reportIds[productId];
    if (!auth.isAuthenticated || auth.token == null || reportId == null) return;
    setState(() => _feedback[productId] = 'submitting');
    try {
      await UserDataApi().submitAiFeedback(
        auth.token!,
        reportId: reportId,
        rating: rating,
      );
      if (!mounted) return;
      setState(() => _feedback[productId] = rating);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('感谢反馈，我们会据此优化解析质量')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _feedback.remove(productId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userDataApiMessage(error, '反馈提交失败'))),
      );
    }
  }

  bool get _focusOptional {
    return widget.featureKey == AiReportFeatureKeys.bazi ||
        widget.featureKey == AiReportFeatureKeys.tiebanShenshu ||
        widget.featureKey == AiReportFeatureKeys.ziweiDoushu;
  }

  String get _defaultDestinyFocus => '整体命盘详解';

  String _buildUserPrompt(AiReportProductConfig config, String focus) {
    return buildAiReportUserPrompt(
      config: config,
      focus: focus,
      sourceJson: widget.sourceJson,
      sourceSummary: widget.sourceSummary,
    );
  }
}

class _AiReportProductTile extends StatelessWidget {
  final AiReportProductConfig config;
  final bool loading;
  final bool busy;
  final String? answer;
  final String? error;
  final String? reportId;
  final bool pending;
  final String? feedback;
  final VoidCallback onGenerate;
  final VoidCallback onOpenReports;
  final ValueChanged<String> onFeedback;
  final VoidCallback onEditQuestion;
  final ServerWalletApi? followupApi;

  const _AiReportProductTile({
    required this.config,
    required this.loading,
    required this.busy,
    required this.answer,
    required this.error,
    required this.reportId,
    required this.pending,
    required this.feedback,
    required this.onGenerate,
    required this.onOpenReports,
    required this.onFeedback,
    required this.onEditQuestion,
    this.followupApi,
  });

  @override
  Widget build(BuildContext context) {
    final hasAnswer = answer?.trim().isNotEmpty == true;
    final canRetry = error != null && !hasAnswer;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GuoXueColors.primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GuoXueColors.primary.withOpacity(0.20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      config.buttonTitle,
                      style: GuoXueTypography.body.copyWith(
                        color: GuoXueColors.inkBlack,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      config.enabled
                          ? config.buttonSubtitle
                          : (config.disabledReason ?? config.buttonSubtitle),
                      style: GuoXueTypography.caption.copyWith(
                        color: GuoXueColors.inkGray,
                        letterSpacing: 0,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                key: Key('ai_report_${config.id}'),
                onPressed: busy || pending || !config.enabled || hasAnswer
                    ? null
                    : onGenerate,
                icon: loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : hasAnswer
                        ? const Icon(Icons.check_circle_outline)
                        : const Icon(Icons.psychology_alt_outlined),
                label: Text(
                  loading
                      ? '生成中'
                      : (pending
                          ? '生成中'
                          : hasAnswer
                              ? '已生成'
                              : (canRetry ? '重新解析' : '生成报告')),
                ),
              ),
            ],
          ),
          if (loading) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(minHeight: 3),
            const SizedBox(height: 6),
            Text(
              '正在生成报告，详细解析可能需要几分钟，请勿重复提交。',
              style: GuoXueTypography.caption.copyWith(
                color: GuoXueColors.inkGray,
                letterSpacing: 0,
              ),
            ),
          ],
          if (pending) ...[
            const SizedBox(height: 10),
            const Text('报告正在生成，完成后可在“我的报告”查看。此订单不会重复扣积分。'),
            TextButton.icon(
              onPressed: onOpenReports,
              icon: const Icon(Icons.description_outlined),
              label: const Text('查看我的报告'),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 10),
            Text(
              error!,
              style: GuoXueTypography.caption.copyWith(
                color: GuoXueColors.error,
                letterSpacing: 0,
                height: 1.4,
              ),
            ),
            if (canRetry)
              TextButton.icon(
                key: Key('ai_report_edit_${config.id}'),
                onPressed: busy || pending ? null : onEditQuestion,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('修改问题'),
              ),
          ],
          if (answer != null) ...[
            const SizedBox(height: 10),
            AiReportContent(text: answer!),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: Key('ai_report_copy_${config.id}'),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: _shareText(answer!)),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('AI 解析内容已复制')),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_all_outlined),
                  label: const Text('复制解析'),
                ),
                OutlinedButton.icon(
                  key: Key('ai_report_share_${config.id}'),
                  onPressed: () => Share.share(_shareText(answer!)),
                  icon: const Icon(Icons.ios_share_outlined),
                  label: const Text('系统分享'),
                ),
              ],
            ),
            if (reportId?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '这份 AI 解析对你有帮助吗？',
                    style: GuoXueTypography.caption.copyWith(
                      color: GuoXueColors.inkGray,
                      letterSpacing: 0,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    key: Key('ai_report_helpful_${config.id}'),
                    tooltip: '有帮助',
                    onPressed: feedback == 'submitting'
                        ? null
                        : () => onFeedback('helpful'),
                    icon: Icon(
                      feedback == 'helpful'
                          ? Icons.thumb_up
                          : Icons.thumb_up_outlined,
                    ),
                  ),
                  IconButton(
                    key: Key('ai_report_not_helpful_${config.id}'),
                    tooltip: '没帮助',
                    onPressed: feedback == 'submitting'
                        ? null
                        : () => onFeedback('not_helpful'),
                    icon: Icon(
                      feedback == 'not_helpful'
                          ? Icons.thumb_down
                          : Icons.thumb_down_outlined,
                    ),
                  ),
                ],
              ),
            ],
            if (reportId?.isNotEmpty == true && followupApi != null)
              AiReportFollowupSection(
                key: ValueKey('ai_followup_$reportId'),
                api: followupApi!,
                reportId: reportId!,
              ),
          ],
        ],
      ),
    );
  }

  String _shareText(String text) {
    return [
      '【国学万宝匣】${config.buttonTitle}',
      '',
      text.trim(),
      '',
      'AI 生成内容，仅供传统文化学习与娱乐参考。',
      'https://guoxuewanbao.cn/?ref=ai_share&utm_source=user_share&utm_medium=share&utm_campaign=${Uri.encodeComponent(config.featureKey)}',
    ].join('\n');
  }
}

class _NoticeText extends StatelessWidget {
  final String text;

  const _NoticeText(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GuoXueTypography.caption.copyWith(
        color: GuoXueColors.inkGray,
        letterSpacing: 0,
        height: 1.4,
      ),
    );
  }
}
