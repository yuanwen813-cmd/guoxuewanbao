import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'wallet_store.dart';

typedef AuthTokenProvider = Future<String?> Function();

class ServerWalletApi {
  final Dio _dio;
  final AuthTokenProvider? _tokenProvider;

  ServerWalletApi({
    Dio? dio,
    String? baseUrl,
    AuthTokenProvider? tokenProvider,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl ?? _defaultBaseUrl,
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 120),
                headers: const {'Content-Type': 'application/json'},
              ),
            ),
        _tokenProvider = tokenProvider;

  static const _configuredBaseUrl = String.fromEnvironment(
    'GUOXUE_API_BASE_URL',
    defaultValue: '',
  );

  static String get _defaultBaseUrl {
    if (_configuredBaseUrl.isNotEmpty) return _configuredBaseUrl;
    return kIsWeb ? '' : 'http://127.0.0.1:8080';
  }

  Future<WalletState> fetchWallet() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/wallet',
        options: await _authOptions(),
      );
      return _walletFromResponse(response.data);
    } on DioException catch (error) {
      throw ServerWalletException.fromDio(error);
    }
  }

  Future<List<WalletTransaction>> fetchTransactions({
    int page = 1,
    int pageSize = 30,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/wallet-transactions',
        queryParameters: {
          'page': page,
          'pageSize': pageSize,
        },
        options: await _authOptions(),
      );
      final data = response.data ?? const <String, dynamic>{};
      final tx = data['transactions'];
      return tx is List
          ? tx
              .map((item) =>
                  WalletTransaction.fromJson(item as Map<String, dynamic>))
              .toList()
          : const [];
    } on DioException catch (error) {
      throw ServerWalletException.fromDio(error);
    }
  }

  Future<RechargeCreateResult> createRecharge({
    required int amountCents,
    required String provider,
    required String tradeType,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/recharge-create',
        data: {
          'provider': provider,
          'tradeType': tradeType,
          'amountCents': amountCents,
        },
        options: await _authOptions(),
      );
      final data = response.data ?? const <String, dynamic>{};
      return RechargeCreateResult.fromJson(data);
    } on DioException catch (error) {
      throw ServerWalletException.fromDio(error);
    }
  }

  Future<RechargeOrder> fetchRechargeStatus({
    String? orderId,
    String? outTradeNo,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/recharge-status',
        queryParameters: {
          if (orderId != null) 'orderId': orderId,
          if (outTradeNo != null) 'outTradeNo': outTradeNo,
        },
        options: await _authOptions(),
      );
      final data = response.data ?? const <String, dynamic>{};
      return RechargeOrder.fromJson(
        data['order'] as Map<String, dynamic>? ?? const {},
      );
    } on DioException catch (error) {
      throw ServerWalletException.fromDio(error);
    }
  }

  Future<RechargeOrder> cancelRecharge({
    String? orderId,
    String? outTradeNo,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/recharge-cancel',
        data: {
          if (orderId != null) 'orderId': orderId,
          if (outTradeNo != null) 'outTradeNo': outTradeNo,
        },
        options: await _authOptions(),
      );
      final data = response.data ?? const <String, dynamic>{};
      return RechargeOrder.fromJson(
        data['order'] as Map<String, dynamic>? ?? const {},
      );
    } on DioException catch (error) {
      throw ServerWalletException.fromDio(error);
    }
  }

  Future<ServerAiReportResult> generateAiReport({
    required String productId,
    required String featureKey,
    required String title,
    required String systemPrompt,
    required String userPrompt,
    required double temperature,
    required int expectedPointsCenti,
    required String requestId,
    String? sourceJson,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/ai-report-generate',
        data: {
          'productId': productId,
          'expectedPointsCenti': expectedPointsCenti,
          'requestId': requestId,
          'featureKey': featureKey,
          'title': title,
          'systemPrompt': systemPrompt,
          'userPrompt': userPrompt,
          'temperature': temperature,
          'questionResultJson': _tryDecodeJson(sourceJson),
        },
        options: (await _authOptions()).copyWith(
          receiveTimeout: const Duration(seconds: 330),
        ),
      );
      final data = response.data ?? const <String, dynamic>{};
      return ServerAiReportResult(
        answer: data['answer'] as String? ?? '',
        model: data['model'] as String? ?? '',
        reportId: (data['report'] as Map<String, dynamic>?)?['id'] as String?,
        pending: data['pending'] == true,
        alreadyPending: data['alreadyPending'] == true,
        wallet: _walletFromResponse(data),
      );
    } on DioException catch (error) {
      final wallet = _maybeWalletFromResponse(error.response?.data);
      if (error.type == DioExceptionType.receiveTimeout) {
        throw const ServerWalletException(
          '等待报告超时，服务端可能仍在处理。请先在我的报告和钱包流水核对结果，避免重复提交。',
        );
      }
      throw ServerWalletException.fromDio(error, wallet: wallet);
    }
  }

  Future<List<ServerAiReport>> fetchAiReports(
      {int page = 1, int pageSize = 50}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/ai-report-list',
        options: await _authOptions(),
        queryParameters: {'page': page, 'pageSize': pageSize},
      );
      final rows = response.data?['reports'];
      return rows is List
          ? rows
              .map(
                  (row) => ServerAiReport.fromJson(row as Map<String, dynamic>))
              .toList()
          : const [];
    } on DioException catch (error) {
      throw ServerWalletException.fromDio(error);
    }
  }

  Future<ServerAiReport> fetchAiReportDetail(String orderId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/ai-report-detail',
        queryParameters: {'orderId': orderId},
        options: await _authOptions(),
      );
      return ServerAiReport.fromJson(
        response.data?['report'] as Map<String, dynamic>? ?? const {},
      );
    } on DioException catch (error) {
      throw ServerWalletException.fromDio(error);
    }
  }

  Future<ServerAiReport?> fetchTodayDailyReport() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/ai-report-daily',
        options: await _authOptions(),
      );
      final data = response.data?['report'];
      return data is Map<String, dynamic>
          ? ServerAiReport.fromJson(data)
          : null;
    } on DioException catch (error) {
      throw ServerWalletException.fromDio(error);
    }
  }

  Future<ServerAiFollowupThread> fetchAiReportFollowups(String reportId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/ai-report-followups',
        queryParameters: {'reportId': reportId},
        options: await _authOptions(),
      );
      return ServerAiFollowupThread.fromJson(
          response.data ?? const <String, dynamic>{});
    } on DioException catch (error) {
      throw ServerWalletException.fromDio(error);
    }
  }

  Future<ServerAiFollowupAskResult> askAiReportFollowup({
    required String reportId,
    required String question,
    required String requestId,
    required int expectedPointsCenti,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/ai-report-followup-ask',
        data: {
          'reportId': reportId,
          'question': question,
          'requestId': requestId,
          'expectedPointsCenti': expectedPointsCenti,
        },
        options: (await _authOptions()).copyWith(
          receiveTimeout: const Duration(seconds: 330),
        ),
      );
      final data = response.data ?? const <String, dynamic>{};
      return ServerAiFollowupAskResult(
        followup: ServerAiFollowup.fromJson(
            data['followup'] as Map<String, dynamic>? ?? const {}),
        wallet: _walletFromResponse(data),
        pending: data['pending'] == true,
        usedCount: data['usedCount'] as int? ?? 0,
        maxCount: data['maxCount'] as int? ?? 10,
      );
    } on DioException catch (error) {
      final wallet = _maybeWalletFromResponse(error.response?.data);
      if (error.type == DioExceptionType.receiveTimeout) {
        throw const ServerWalletException(
          '等待回答超时，服务端可能仍在处理。请稍后刷新查看，重复提交同一问题不会重复扣积分。',
        );
      }
      throw ServerWalletException.fromDio(error, wallet: wallet);
    }
  }

  Future<Options> _authOptions() async {
    final token = await _tokenProvider?.call();
    if (token == null || token.isEmpty) {
      return Options();
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  Object _tryDecodeJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String, dynamic>{};
    try {
      return jsonDecode(raw);
    } catch (_) {
      return {'raw': raw};
    }
  }

  WalletState _walletFromResponse(Map<String, dynamic>? data) {
    final wallet = data?['wallet'];
    if (wallet is Map<String, dynamic>) {
      return WalletState.fromJson(wallet);
    }
    return const WalletState();
  }

  WalletState? _maybeWalletFromResponse(Object? data) {
    if (data is Map<String, dynamic> &&
        data['wallet'] is Map<String, dynamic>) {
      return WalletState.fromJson(data['wallet'] as Map<String, dynamic>);
    }
    return null;
  }
}

class ServerAiReportResult {
  final String answer;
  final String model;
  final String? reportId;
  final bool pending;
  final bool alreadyPending;
  final WalletState wallet;

  const ServerAiReportResult({
    required this.answer,
    required this.model,
    required this.wallet,
    this.reportId,
    this.pending = false,
    this.alreadyPending = false,
  });
}

class ServerAiReport {
  final String id;
  final String productId;
  final String status;
  final int priceCents;
  final String? resultText;
  final String? errorMessage;
  final DateTime? createdAt;
  final Map<String, dynamic> source;

  const ServerAiReport({
    required this.id,
    required this.productId,
    required this.status,
    required this.priceCents,
    this.resultText,
    this.errorMessage,
    this.createdAt,
    this.source = const {},
  });

  factory ServerAiReport.fromJson(Map<String, dynamic> json) => ServerAiReport(
        id: json['id'] as String? ?? '',
        productId: json['productId'] as String? ?? '',
        status: json['status'] as String? ?? '',
        priceCents: json['priceCents'] as int? ?? 0,
        resultText: json['resultText'] as String?,
        errorMessage: json['errorMessage'] as String?,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
        source: json['source'] is Map<String, dynamic>
            ? json['source'] as Map<String, dynamic>
            : const {},
      );
}

class ServerAiFollowup {
  final String id;
  final String question;
  final String answer;
  final String status;
  final int priceCents;
  final String? errorMessage;
  final DateTime? createdAt;

  const ServerAiFollowup({
    required this.id,
    required this.question,
    required this.answer,
    required this.status,
    required this.priceCents,
    this.errorMessage,
    this.createdAt,
  });

  bool get completed => status == 'completed' && answer.trim().isNotEmpty;
  bool get generating => status == 'generating';
  bool get refunded => status == 'refunded';

  factory ServerAiFollowup.fromJson(Map<String, dynamic> json) =>
      ServerAiFollowup(
        id: json['id'] as String? ?? '',
        question: json['question'] as String? ?? '',
        answer: json['answer'] as String? ?? '',
        status: json['status'] as String? ?? '',
        priceCents: json['priceCents'] as int? ?? 0,
        errorMessage: json['errorMessage'] as String?,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      );
}

class ServerAiFollowupThread {
  final List<ServerAiFollowup> items;
  final int usedCount;
  final int maxCount;
  final int priceCents;
  final int questionMaxChars;

  const ServerAiFollowupThread({
    this.items = const [],
    this.usedCount = 0,
    this.maxCount = 10,
    this.priceCents = 100,
    this.questionMaxChars = 300,
  });

  factory ServerAiFollowupThread.fromJson(Map<String, dynamic> json) {
    final rows = json['items'];
    return ServerAiFollowupThread(
      items: rows is List
          ? rows
              .whereType<Map<String, dynamic>>()
              .map(ServerAiFollowup.fromJson)
              .toList()
          : const [],
      usedCount: json['usedCount'] as int? ?? 0,
      maxCount: json['maxCount'] as int? ?? 10,
      priceCents: json['priceCents'] as int? ?? 100,
      questionMaxChars: json['questionMaxChars'] as int? ?? 300,
    );
  }
}

class ServerAiFollowupAskResult {
  final ServerAiFollowup followup;
  final WalletState wallet;
  final bool pending;
  final int usedCount;
  final int maxCount;

  const ServerAiFollowupAskResult({
    required this.followup,
    required this.wallet,
    required this.pending,
    required this.usedCount,
    required this.maxCount,
  });
}

class RechargeCreateResult {
  final RechargeOrder order;
  final RechargePayment payment;
  final WalletState wallet;

  const RechargeCreateResult({
    required this.order,
    required this.payment,
    required this.wallet,
  });

  factory RechargeCreateResult.fromJson(Map<String, dynamic> json) {
    return RechargeCreateResult(
      order: RechargeOrder.fromJson(
        json['order'] as Map<String, dynamic>? ?? const {},
      ),
      payment: RechargePayment.fromJson(
        json['payment'] as Map<String, dynamic>? ?? const {},
      ),
      wallet: WalletState.fromJson(
        json['wallet'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }
}

class RechargeOrder {
  final String id;
  final String outTradeNo;
  final String provider;
  final String tradeType;
  final int amountCents;
  final String status;

  const RechargeOrder({
    required this.id,
    required this.outTradeNo,
    required this.provider,
    required this.tradeType,
    required this.amountCents,
    required this.status,
  });

  factory RechargeOrder.fromJson(Map<String, dynamic> json) {
    return RechargeOrder(
      id: json['id'] as String? ?? '',
      outTradeNo: json['outTradeNo'] as String? ??
          json['out_trade_no'] as String? ??
          '',
      provider: json['provider'] as String? ?? '',
      tradeType:
          json['tradeType'] as String? ?? json['trade_type'] as String? ?? '',
      amountCents: json['amountCents'] as int? ??
          int.tryParse('${json['amount_cents']}') ??
          0,
      status: json['status'] as String? ?? '',
    );
  }
}

class RechargePayment {
  final String provider;
  final String tradeType;
  final bool paymentReady;
  final String? codeUrl;
  final String? payUrl;
  final String? message;

  const RechargePayment({
    required this.provider,
    required this.tradeType,
    required this.paymentReady,
    this.codeUrl,
    this.payUrl,
    this.message,
  });

  factory RechargePayment.fromJson(Map<String, dynamic> json) {
    return RechargePayment(
      provider: json['provider'] as String? ?? '',
      tradeType:
          json['tradeType'] as String? ?? json['trade_type'] as String? ?? '',
      paymentReady: json['paymentReady'] as bool? ?? false,
      codeUrl: json['codeUrl'] as String? ?? json['code_url'] as String?,
      payUrl: json['payUrl'] as String? ?? json['pay_url'] as String?,
      message: json['message'] as String?,
    );
  }
}

class ServerWalletException implements Exception {
  final String message;
  final int? statusCode;
  final WalletState? wallet;
  final bool refunded;

  const ServerWalletException(
    this.message, {
    this.statusCode,
    this.wallet,
    this.refunded = false,
  });

  factory ServerWalletException.fromDio(
    DioException error, {
    WalletState? wallet,
  }) {
    final data = error.response?.data;
    final message = data is Map<String, dynamic>
        ? data['error'] as String? ?? data['message'] as String?
        : null;
    return ServerWalletException(
      message ?? '服务端暂时不可用，请稍后再试',
      statusCode: error.response?.statusCode,
      wallet: wallet,
      refunded: data is Map<String, dynamic> &&
          (data['refunded'] == true ||
              (data['report'] is Map<String, dynamic> &&
                  (data['report'] as Map<String, dynamic>)['status'] ==
                      'refunded')),
    );
  }

  @override
  String toString() => message;
}
