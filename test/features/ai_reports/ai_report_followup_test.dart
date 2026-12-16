import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guoxueapp/features/ai_reports/ai_report_followup_section.dart';
import 'package:guoxueapp/features/auth/auth_store.dart';
import 'package:guoxueapp/features/wallet/server_wallet_api.dart';
import 'package:guoxueapp/features/wallet/wallet_store.dart';

ServerAiFollowup item(String id, String q, String a,
        {String status = 'completed'}) =>
    ServerAiFollowup(
        id: id, question: q, answer: a, status: status, priceCents: 100);

class FollowupApi extends ServerWalletApi {
  ServerAiFollowupThread thread = const ServerAiFollowupThread();
  ServerWalletException? askError;
  final asked = <Map<String, Object>>[];

  @override
  Future<ServerAiFollowupThread> fetchAiReportFollowups(
          String reportId) async =>
      thread;

  @override
  Future<ServerAiFollowupAskResult> askAiReportFollowup({
    required String reportId,
    required String question,
    required String requestId,
    required int expectedPointsCenti,
  }) async {
    asked.add({
      'reportId': reportId,
      'question': question,
      'requestId': requestId,
      'price': expectedPointsCenti,
    });
    if (askError != null) throw askError!;
    return ServerAiFollowupAskResult(
      followup: item('f-new', question, '**九五**表示时机成熟。'),
      wallet: const WalletState(balanceCents: 900),
      pending: false,
      usedCount: thread.usedCount + 1,
      maxCount: 10,
    );
  }
}

Widget host(FollowupApi api) => ProviderScope(
      overrides: [
        authStoreProvider.overrideWith((ref) => AuthStore(
            initialState: const AuthState(
                initialized: true,
                token: 'test',
                user: AppUser(id: 'owner')))),
        walletStoreProvider
            .overrideWith((ref) => WalletStore(useServer: false)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiReportFollowupSection(api: api, reportId: 'report-1'),
          ),
        ),
      ),
    );

void main() {
  testWidgets('shows history, confirms 1 point and appends the answer',
      (tester) async {
    final api = FollowupApi()
      ..thread = ServerAiFollowupThread(
          items: [item('f1', '动爻指什么？', '动爻是变化之处。')], usedCount: 1);
    await tester.pumpWidget(host(api));
    await tester.pumpAndSettle();

    expect(find.text('已用 1/10'), findsOneWidget);
    expect(find.text('动爻指什么？'), findsOneWidget);
    expect(find.text('动爻是变化之处。'), findsOneWidget);

    await tester.enterText(
        find.byKey(const Key('ai_followup_input')), '  为什么说时机成熟？ ');
    await tester.tap(find.byKey(const Key('ai_followup_send')));
    await tester.pumpAndSettle();
    expect(find.textContaining('本次追问将消耗 1 积分'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai_followup_confirm')));
    await tester.pumpAndSettle();

    expect(api.asked.single['question'], '为什么说时机成熟？');
    expect(api.asked.single['price'], 100);
    expect(find.text('已用 2/10'), findsOneWidget);
    expect(find.text('为什么说时机成熟？'), findsOneWidget);
    expect(find.textContaining('表示时机成熟'), findsOneWidget);
  });

  testWidgets('cancelling the confirmation never calls the server',
      (tester) async {
    final api = FollowupApi();
    await tester.pumpWidget(host(api));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ai_followup_input')), '问题');
    await tester.tap(find.byKey(const Key('ai_followup_send')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(api.asked, isEmpty);
  });

  testWidgets('hides the input after 10 follow-ups', (tester) async {
    final api = FollowupApi()
      ..thread = ServerAiFollowupThread(
          items: [for (var i = 0; i < 10; i++) item('f$i', '问$i', '答$i')],
          usedCount: 10);
    await tester.pumpWidget(host(api));
    await tester.pumpAndSettle();
    expect(find.text('已用 10/10'), findsOneWidget);
    expect(find.byKey(const Key('ai_followup_input')), findsNothing);
    expect(find.textContaining('10 次追问已用完'), findsOneWidget);
  });

  testWidgets('insufficient points offers recharge and keeps the question',
      (tester) async {
    final api = FollowupApi()
      ..askError = const ServerWalletException('积分不足，请先充值后再追问',
          statusCode: 402);
    await tester.pumpWidget(host(api));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ai_followup_input')), '问题');
    await tester.tap(find.byKey(const Key('ai_followup_send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai_followup_confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_followup_error')), findsOneWidget);
    expect(find.text('去充值'), findsOneWidget);
    expect(find.text('问题'), findsOneWidget);
  });
}
