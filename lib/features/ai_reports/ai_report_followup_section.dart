import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../app/theme/guoxue_colors.dart';
import '../../app/theme/guoxue_typography.dart';
import '../auth/auth_store.dart';
import '../wallet/server_wallet_api.dart';
import '../wallet/wallet_store.dart';
import 'ai_report_content.dart';

/// Paid follow-up Q&A embedded under a completed AI report.
/// Each question costs 1 point, at most 10 per report (enforced by the server).
class AiReportFollowupSection extends ConsumerStatefulWidget {
  final ServerWalletApi api;
  final String reportId;

  const AiReportFollowupSection({
    super.key,
    required this.api,
    required this.reportId,
  });

  @override
  ConsumerState<AiReportFollowupSection> createState() =>
      _AiReportFollowupSectionState();
}

class _AiReportFollowupSectionState
    extends ConsumerState<AiReportFollowupSection> {
  final _controller = TextEditingController();
  final Map<String, String> _requestIds = {};
  ServerAiFollowupThread _thread = const ServerAiFollowupThread();
  String? _userId;
  bool _loading = true;
  bool _loadFailed = false;
  bool _asking = false;
  String? _error;
  String? _askingQuestion;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _userId = ref.read(authStoreProvider).user?.id;
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant AiReportFollowupSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reportId != widget.reportId) {
      _requestIds.clear();
      _thread = const ServerAiFollowupThread();
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _controller.dispose();
    super.dispose();
  }

  bool get _sameUser => ref.read(authStoreProvider).user?.id == _userId;

  bool get _hasGenerating => _thread.items.any((item) => item.generating);

  int get _remaining =>
      (_thread.maxCount - _thread.usedCount).clamp(0, _thread.maxCount);

  void _syncPolling() {
    if (_hasGenerating) {
      _poll ??= Timer.periodic(const Duration(seconds: 10), (_) {
        unawaited(_load(quiet: true));
      });
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  Future<void> _load({bool quiet = false}) async {
    if (_userId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (!quiet && mounted) {
      setState(() {
        _loading = true;
        _loadFailed = false;
      });
    }
    try {
      final thread = await widget.api.fetchAiReportFollowups(widget.reportId);
      if (!mounted || !_sameUser) return;
      final hadGenerating = _hasGenerating;
      setState(() {
        _thread = thread;
        _loadFailed = false;
      });
      if (hadGenerating &&
          !_hasGenerating &&
          thread.items.isNotEmpty &&
          thread.items.last.refunded) {
        unawaited(_syncWalletQuietly());
      }
    } catch (_) {
      if (mounted && !quiet) setState(() => _loadFailed = true);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _syncPolling();
      }
    }
  }

  Future<void> _syncWalletQuietly() async {
    try {
      await ref.read(walletStoreProvider.notifier).syncFromServer();
    } catch (_) {
      // The server ledger is authoritative; the next refresh reconciles it.
    }
  }

  Future<void> _ask() async {
    final question = _controller.text.trim();
    if (_asking || question.isEmpty) return;
    if (question.characters.length > _thread.questionMaxChars) {
      setState(() => _error = '追问内容请控制在 ${_thread.questionMaxChars} 字以内');
      return;
    }
    if (_remaining <= 0) {
      setState(() => _error = '这份解析的追问次数已用完');
      return;
    }
    final balance = ref.read(walletStoreProvider).balanceCents;
    final price = _thread.priceCents;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认追问'),
        content: Text(
          '本次追问将消耗 ${formatPointsCenti(price)}，当前余额 ${formatPointsCenti(balance)}。\n'
          'AI 回答失败会自动退回积分。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('ai_followup_confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认提问'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_sameUser) return;

    final requestId =
        _requestIds.putIfAbsent(question, () => const Uuid().v4());
    setState(() {
      _asking = true;
      _askingQuestion = question;
      _error = null;
    });
    try {
      final result = await widget.api.askAiReportFollowup(
        reportId: widget.reportId,
        question: question,
        requestId: requestId,
        expectedPointsCenti: price,
      );
      if (!mounted || !_sameUser) return;
      await ref.read(walletStoreProvider.notifier).replaceFromServer(
            result.wallet,
          );
      if (!mounted) return;
      _requestIds.remove(question);
      _controller.clear();
      setState(() {
        final items = [
          for (final item in _thread.items)
            if (item.id != result.followup.id) item,
          result.followup,
        ];
        _thread = ServerAiFollowupThread(
          items: items,
          usedCount: result.usedCount,
          maxCount: result.maxCount,
          priceCents: _thread.priceCents,
          questionMaxChars: _thread.questionMaxChars,
        );
      });
      if (result.followup.completed) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              '本次追问消耗 ${formatPointsCenti(price)}，剩余 ${formatPointsCenti(ref.read(walletStoreProvider).balanceCents)}'),
        ));
      }
    } on ServerWalletException catch (error) {
      if (!mounted || !_sameUser) return;
      if (error.wallet != null) {
        await ref
            .read(walletStoreProvider.notifier)
            .replaceFromServer(error.wallet!);
      }
      // A definitive server answer frees the request id; network-level
      // uncertainty keeps it so a retry cannot be charged twice.
      if (error.statusCode != null) _requestIds.remove(question);
      if (!mounted) return;
      setState(() {
        _error = error.statusCode == 402 ? '${error.message}。' : error.message;
      });
      if (error.statusCode == 409) unawaited(_load(quiet: true));
    } catch (_) {
      if (mounted) setState(() => _error = '追问提交失败，请稍后再试。');
    } finally {
      if (mounted) {
        setState(() {
          _asking = false;
          _askingQuestion = null;
        });
        _syncPolling();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _asking || _hasGenerating;
    final exhausted = !_loading && !_loadFailed && _remaining <= 0;
    return Container(
      key: Key('ai_followup_section_${widget.reportId}'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GuoXueColors.gold.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.forum_outlined,
                  size: 18, color: GuoXueColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '对解析有疑问？向 AI 追问',
                  style: GuoXueTypography.body.copyWith(
                    color: GuoXueColors.inkBlack,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
              ),
              if (!_loading && !_loadFailed)
                Text(
                  '已用 ${_thread.usedCount}/${_thread.maxCount}',
                  key: const Key('ai_followup_usage'),
                  style: GuoXueTypography.caption.copyWith(
                    color: GuoXueColors.inkGray,
                    letterSpacing: 0,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '围绕本次卦象/命盘和解析内容答疑，每次 ${formatPointsCenti(_thread.priceCents)}，'
            '每份解析最多 ${_thread.maxCount} 次；回答失败自动退回积分。',
            style: GuoXueTypography.caption.copyWith(
              color: GuoXueColors.inkGray,
              letterSpacing: 0,
              height: 1.4,
            ),
          ),
          if (_loading) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (_loadFailed)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _load(),
                icon: const Icon(Icons.refresh),
                label: const Text('追问记录读取失败，点击重试'),
              ),
            ),
          for (final item in _thread.items) _FollowupItem(item: item),
          if (_asking && _askingQuestion != null)
            _FollowupItem(
              item: ServerAiFollowup(
                id: 'asking',
                question: _askingQuestion!,
                answer: '',
                status: 'generating',
                priceCents: _thread.priceCents,
              ),
            ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              key: const Key('ai_followup_error'),
              style: GuoXueTypography.caption.copyWith(
                color: GuoXueColors.error,
                letterSpacing: 0,
                height: 1.4,
              ),
            ),
            if (_error!.contains('积分不足'))
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => context.push('/wallet'),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('去充值'),
                ),
              ),
          ],
          if (!_loading && !_loadFailed) ...[
            const SizedBox(height: 10),
            if (exhausted)
              Text(
                '这份解析的 ${_thread.maxCount} 次追问已用完。如有新的问题，建议重新起卦或生成新的解析。',
                style: GuoXueTypography.caption.copyWith(
                  color: GuoXueColors.inkGray,
                  letterSpacing: 0,
                  height: 1.4,
                ),
              )
            else ...[
              TextField(
                key: const Key('ai_followup_input'),
                controller: _controller,
                enabled: !busy,
                minLines: 1,
                maxLines: 4,
                maxLength: _thread.questionMaxChars,
                decoration: const InputDecoration(
                  hintText: '例如：动爻那句话具体指什么？对我的问题意味着什么？',
                  isDense: true,
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: const Key('ai_followup_send'),
                  onPressed: busy ? null : _ask,
                  icon: _asking
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_outlined),
                  label: Text(_asking
                      ? '回答中'
                      : '追问（${formatPointsCenti(_thread.priceCents)}）'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _FollowupItem extends StatelessWidget {
  final ServerAiFollowup item;

  const _FollowupItem({required this.item});

  @override
  Widget build(BuildContext context) {
    final caption = GuoXueTypography.caption.copyWith(
      color: GuoXueColors.inkGray,
      letterSpacing: 0,
      height: 1.4,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 520),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: GuoXueColors.primary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                item.question,
                style: GuoXueTypography.body.copyWith(
                  color: GuoXueColors.inkBlack,
                  letterSpacing: 0,
                  height: 1.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (item.completed) ...[
            AiReportContent(text: item.answer),
            Text('AI 生成内容，仅供传统文化学习与娱乐参考', style: caption),
          ] else if (item.generating) ...[
            const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 4),
            Text('AI 正在结合卦象与解析回答，通常需要几十秒，请勿重复提交。', style: caption),
          ] else if (item.refunded)
            Text(
              '本次追问未能完成，${formatPointsCenti(item.priceCents)}已自动退回，可重新提问。',
              style: caption,
            ),
        ],
      ),
    );
  }
}
