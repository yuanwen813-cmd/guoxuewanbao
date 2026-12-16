const { generateAiReport, getAiReportDetail } = require('../server/aiReportService');
const { askFollowup, listFollowups } = require('../server/aiFollowupService');
const {
  adjustWallet,
  getAdminDashboard,
  getAiReportDetailForAdmin,
  getUserDetail,
  listAiReportOrders,
  listAuditLogs,
  listServiceEvents,
  listRechargeOrders,
  listUsers,
  listWalletTransactions: listAdminWalletTransactions,
  requireAdmin,
  sendAdminCode,
  verifyAdminCode,
} = require('../server/adminService');
const { getAlipayRuntimeStatus } = require('../server/alipay');
const {
  getAuthRuntimeStatus,
  requireUser,
  sendPhoneCode,
  verifyPhoneCode,
} = require('../server/auth');
const { createRecharge, handleAlipayNotify, handleWechatNotify } = require('../server/paymentService');
const {
  handleApi,
  parseUrl,
  readJson,
  sendJson,
  sendText,
} = require('../server/response');
const { readRawBody } = require('../server/rawBody');
const {
  assertRequestRateLimit,
  requireDebugAccess,
} = require('../server/security');
const {
  cancelRechargeOrderForUser,
  getRechargeOrderForUser,
  getWallet,
  getTodayDailyReport,
  listAiReportsForUser,
  listWalletTransactions,
} = require('../server/walletService');
const {
  deleteAccountData,
  exportAccountData,
  getUserData,
  recordAttribution,
  saveAiReportFeedback,
  syncUserData,
} = require('../server/userDataService');

function requestPath(req) {
  const url = parseUrl(req);
  const queryPath = url.searchParams.get('path');
  const rawPath = queryPath || url.pathname.replace(/^\/api\/?/, '');
  return String(rawPath || 'health').replace(/^\/+|\/+$/g, '');
}

const routes = {
  health: handleApi(['GET'], async (_req, res) => {
    sendJson(res, 200, {
      ok: true,
      service: 'guoxueapp-api',
      runtime: 'vercel',
      wallet: 'supabase',
      time: new Date().toISOString(),
    });
  }),

  'auth-send-code': handleApi(['POST'], async (req, res) => {
    const body = await readJson(req);
    await sendPhoneCode(body.phone, { req });
    sendJson(res, 200, { ok: true });
  }),

  'auth-verify-code': handleApi(['POST'], async (req, res) => {
    const body = await readJson(req);
    const result = await verifyPhoneCode(body.phone, body.code);
    sendJson(res, 200, {
      ok: true,
      token: result.token,
      user: result.user,
      registrationBonus: result.registrationBonus,
    });
  }),

  'auth-debug': handleApi(['GET'], async (req, res) => {
    requireDebugAccess(req);
    sendJson(res, 200, {
      ok: true,
      auth: getAuthRuntimeStatus(),
    });
  }),

  'payment-debug': handleApi(['GET'], async (req, res) => {
    requireDebugAccess(req);
    sendJson(res, 200, {
      ok: true,
      alipay: getAlipayRuntimeStatus(),
    });
  }),

  'auth-me': handleApi(['GET'], async (req, res) => {
    const current = await requireUser(req);
    sendJson(res, 200, {
      ok: true,
      user: current.appUser,
    });
  }),

  'user-data': handleApi(['GET', 'POST'], async (req, res) => {
    const current = await requireUser(req);
    if (req.method === 'POST') {
      assertRequestRateLimit(req, {
        name: `user-data:${current.appUser.id}`,
        max: 120,
        windowMs: 60 * 60 * 1000,
      });
    }
    const data = req.method === 'GET'
      ? await getUserData(current.appUser.id)
      : await syncUserData(
          current.appUser.id,
          await readJson(req, { maxBytes: 512 * 1024 }),
        );
    sendJson(res, 200, { ok: true, data });
  }),

  'account-export': handleApi(['GET'], async (req, res) => {
    const current = await requireUser(req);
    assertRequestRateLimit(req, {
      name: `account-export:${current.appUser.id}`,
      max: 10,
      windowMs: 60 * 60 * 1000,
    });
    const data = await exportAccountData(current.appUser.id);
    sendJson(res, 200, { ok: true, data });
  }),

  'account-delete': handleApi(['POST'], async (req, res) => {
    const current = await requireUser(req);
    assertRequestRateLimit(req, {
      name: `account-delete:${current.appUser.id}`,
      max: 5,
      windowMs: 60 * 60 * 1000,
    });
    const result = await deleteAccountData(
      current.appUser.id,
      await readJson(req),
    );
    sendJson(res, 200, { ok: true, result });
  }),

  'ai-report-feedback': handleApi(['POST'], async (req, res) => {
    const current = await requireUser(req);
    assertRequestRateLimit(req, {
      name: `ai-report-feedback:${current.appUser.id}`,
      max: 60,
      windowMs: 60 * 60 * 1000,
    });
    const feedback = await saveAiReportFeedback(
      current.appUser.id,
      await readJson(req),
    );
    sendJson(res, 200, { ok: true, feedback });
  }),

  'attribution-record': handleApi(['POST'], async (req, res) => {
    const current = await requireUser(req);
    assertRequestRateLimit(req, {
      name: `attribution-record:${current.appUser.id}`,
      max: 12,
      windowMs: 60 * 60 * 1000,
    });
    const attribution = await recordAttribution(
      current.appUser.id,
      await readJson(req),
    );
    sendJson(res, 200, { ok: true, attribution });
  }),

  wallet: handleApi(['GET'], async (req, res) => {
    const current = await requireUser(req);
    const wallet = await getWallet(current.appUser.id);
    const transactions = await listWalletTransactions(current.appUser.id, {
      page: 1,
      pageSize: 20,
    });
    sendJson(res, 200, {
      ok: true,
      wallet: {
        ...wallet,
        transactions,
      },
    });
  }),

  'wallet-transactions': handleApi(['GET'], async (req, res) => {
    const current = await requireUser(req);
    const url = parseUrl(req);
    const page = Number(url.searchParams.get('page') || 1);
    const pageSize = Number(url.searchParams.get('pageSize') || 30);
    const transactions = await listWalletTransactions(current.appUser.id, {
      page,
      pageSize,
    });
    sendJson(res, 200, {
      ok: true,
      transactions,
      page,
      pageSize,
    });
  }),

  'recharge-create': handleApi(['POST'], async (req, res) => {
    const current = await requireUser(req);
    const body = await readJson(req);
    const result = await createRecharge({
      userId: current.appUser.id,
      provider: body.provider,
      tradeType: body.tradeType,
      amountCents: body.amountCents,
    });
    const wallet = await getWallet(current.appUser.id);
    const transactions = await listWalletTransactions(current.appUser.id, {
      page: 1,
      pageSize: 20,
    });
    sendJson(res, 200, {
      ok: true,
      order: result.order,
      payment: result.payment,
      wallet: {
        ...wallet,
        transactions,
      },
    });
  }),

  'recharge-status': handleApi(['GET'], async (req, res) => {
    const current = await requireUser(req);
    const url = parseUrl(req);
    const order = await getRechargeOrderForUser({
      userId: current.appUser.id,
      orderId: url.searchParams.get('orderId'),
      outTradeNo: url.searchParams.get('outTradeNo'),
    });
    sendJson(res, 200, {
      ok: true,
      order,
    });
  }),

  'recharge-cancel': handleApi(['POST'], async (req, res) => {
    const current = await requireUser(req);
    const body = await readJson(req);
    const order = await cancelRechargeOrderForUser({
      userId: current.appUser.id,
      orderId: body.orderId,
      outTradeNo: body.outTradeNo,
    });
    sendJson(res, 200, {
      ok: true,
      order,
    });
  }),

  'pay-wechat-create': handleApi(['POST'], async (req, res) => {
    const current = await requireUser(req);
    const body = await readJson(req);
    const result = await createRecharge({
      userId: current.appUser.id,
      provider: 'wechat',
      tradeType: body.tradeType || 'web_native',
      amountCents: body.amountCents,
    });
    sendJson(res, 200, {
      ok: true,
      order: result.order,
      payment: result.payment,
    });
  }),

  'pay-wechat-notify': handleApi(['POST'], async (req, res) => {
    const rawBody = await readRawBody(req, { maxBytes: 64 * 1024 });
    try {
      assertRequestRateLimit(req, {
        name: 'pay-wechat-notify',
        windowMs: 60 * 1000,
        max: Number(process.env.PAY_NOTIFY_MAX_PER_MINUTE || 60),
        message: '支付通知过于频繁',
      });
      await handleWechatNotify({ headers: req.headers || {}, rawBody });
      sendJson(res, 200, { code: 'SUCCESS', message: '成功' });
    } catch (error) {
      sendJson(res, 500, {
        code: 'FAIL',
        message: error.message || '支付通知处理失败',
      });
    }
  }),

  'pay-alipay-create': handleApi(['POST'], async (req, res) => {
    const current = await requireUser(req);
    const body = await readJson(req);
    const result = await createRecharge({
      userId: current.appUser.id,
      provider: 'alipay',
      tradeType: body.tradeType || 'web_pc',
      amountCents: body.amountCents,
    });
    sendJson(res, 200, {
      ok: true,
      order: result.order,
      payment: result.payment,
    });
  }),

  'pay-alipay-notify': handleApi(['POST'], async (req, res) => {
    const rawBody = await readRawBody(req, { maxBytes: 64 * 1024 });
    try {
      assertRequestRateLimit(req, {
        name: 'pay-alipay-notify',
        windowMs: 60 * 1000,
        max: Number(process.env.PAY_NOTIFY_MAX_PER_MINUTE || 60),
        message: '支付通知过于频繁',
      });
      await handleAlipayNotify({ headers: req.headers || {}, rawBody });
      sendText(res, 200, 'success');
    } catch (_) {
      sendText(res, 200, 'failure');
    }
  }),

  'ai-report-generate': handleApi(['POST'], async (req, res) => {
    const current = await requireUser(req);
    const body = await readJson(req);
    const result = await generateAiReport({
      userId: current.appUser.id,
      body,
    });
    sendJson(res, result.pending ? 202 : 200, {
      ok: true,
      pending: Boolean(result.pending),
      alreadyPending: Boolean(result.alreadyPending),
      answer: result.answer,
      model: result.model,
      report: result.report,
      wallet: result.wallet,
    });
  }),

  'ai-report-daily': handleApi(['GET'], async (req, res) => {
    const current = await requireUser(req);
    sendJson(res, 200, { ok: true, report: await getTodayDailyReport(current.appUser.id) });
  }),

  'ai-report-detail': handleApi(['GET'], async (req, res) => {
    const current = await requireUser(req);
    const url = parseUrl(req);
    const report = await getAiReportDetail({
      userId: current.appUser.id,
      orderId: url.searchParams.get('orderId'),
    });
    sendJson(res, 200, {
      ok: true,
      report,
    });
  }),

  'ai-report-list': handleApi(['GET'], async (req, res) => {
    const current = await requireUser(req);
    const url = parseUrl(req);
    const reports = await listAiReportsForUser(current.appUser.id, {
      page: url.searchParams.get('page') ?? 1,
      pageSize: url.searchParams.get('pageSize') ?? 50,
    });
    sendJson(res, 200, { ok: true, reports });
  }),

  'ai-report-followups': handleApi(['GET'], async (req, res) => {
    const current = await requireUser(req);
    const url = parseUrl(req);
    const thread = await listFollowups({
      userId: current.appUser.id,
      reportId: url.searchParams.get('reportId'),
    });
    sendJson(res, 200, { ok: true, ...thread });
  }),

  'ai-report-followup-ask': handleApi(['POST'], async (req, res) => {
    const current = await requireUser(req);
    assertRequestRateLimit(req, {
      name: `ai-report-followup-ask:${current.appUser.id}`,
      max: 30,
      windowMs: 10 * 60 * 1000,
      message: '追问过于频繁，请稍后再试',
    });
    const result = await askFollowup({
      userId: current.appUser.id,
      body: await readJson(req),
    });
    sendJson(res, result.pending ? 202 : 200, { ok: true, ...result });
  }),

  'admin-auth-send-code': handleApi(['POST'], async (req, res) => {
    const body = await readJson(req);
    await sendAdminCode(body.phone, { req });
    sendJson(res, 200, { ok: true });
  }),

  'admin-auth-verify-code': handleApi(['POST'], async (req, res) => {
    const body = await readJson(req);
    const result = await verifyAdminCode(body.phone, body.code, { req });
    sendJson(res, 200, {
      ok: true,
      token: result.token,
      admin: result.admin,
    });
  }),

  'admin-me': handleApi(['GET'], async (req, res) => {
    const admin = await requireAdmin(req, 'admin:read');
    sendJson(res, 200, { ok: true, admin });
  }),

  'admin-dashboard': handleApi(['GET'], async (req, res) => {
    await requireAdmin(req, 'admin:read');
    const dashboard = await getAdminDashboard();
    sendJson(res, 200, { ok: true, dashboard });
  }),

  'admin-users': handleApi(['GET'], async (req, res) => {
    await requireAdmin(req, 'admin:read');
    const url = parseUrl(req);
    const result = await listUsers({
      q: url.searchParams.get('q'),
      status: url.searchParams.get('status'),
      page: url.searchParams.get('page'),
      pageSize: url.searchParams.get('pageSize'),
    });
    sendJson(res, 200, { ok: true, ...result });
  }),

  'admin-user-detail': handleApi(['GET'], async (req, res) => {
    await requireAdmin(req, 'admin:read');
    const url = parseUrl(req);
    const result = await getUserDetail({
      userId: url.searchParams.get('userId'),
      phone: url.searchParams.get('phone'),
    });
    sendJson(res, 200, { ok: true, ...result });
  }),

  'admin-wallet-transactions': handleApi(['GET'], async (req, res) => {
    await requireAdmin(req, 'admin:read');
    const url = parseUrl(req);
    const result = await listAdminWalletTransactions({
      userId: url.searchParams.get('userId'),
      page: url.searchParams.get('page'),
      pageSize: url.searchParams.get('pageSize'),
    });
    sendJson(res, 200, { ok: true, ...result });
  }),

  'admin-recharge-orders': handleApi(['GET'], async (req, res) => {
    await requireAdmin(req, 'admin:read');
    const url = parseUrl(req);
    const result = await listRechargeOrders({
      userId: url.searchParams.get('userId'),
      status: url.searchParams.get('status'),
      provider: url.searchParams.get('provider'),
      outTradeNo: url.searchParams.get('outTradeNo'),
      page: url.searchParams.get('page'),
      pageSize: url.searchParams.get('pageSize'),
    });
    sendJson(res, 200, { ok: true, ...result });
  }),

  'admin-ai-report-orders': handleApi(['GET'], async (req, res) => {
    await requireAdmin(req, 'admin:read');
    const url = parseUrl(req);
    const result = await listAiReportOrders({
      userId: url.searchParams.get('userId'),
      status: url.searchParams.get('status'),
      productId: url.searchParams.get('productId'),
      page: url.searchParams.get('page'),
      pageSize: url.searchParams.get('pageSize'),
    });
    sendJson(res, 200, { ok: true, ...result });
  }),

  'admin-ai-report-detail': handleApi(['GET'], async (req, res) => {
    await requireAdmin(req, 'admin:read');
    const url = parseUrl(req);
    const report = await getAiReportDetailForAdmin({
      orderId: url.searchParams.get('orderId'),
    });
    sendJson(res, 200, { ok: true, report });
  }),

  'admin-wallet-adjust': handleApi(['POST'], async (req, res) => {
    const admin = await requireAdmin(req, 'wallet:adjust');
    const body = await readJson(req);
    const result = await adjustWallet({
      admin,
      userId: body.userId,
      amountCents: body.amountCents,
      reason: body.reason,
      req,
    });
    sendJson(res, 200, { ok: true, ...result });
  }),

  'admin-audit-logs': handleApi(['GET'], async (req, res) => {
    await requireAdmin(req, 'audit:read');
    const url = parseUrl(req);
    const result = await listAuditLogs({
      action: url.searchParams.get('action'),
      targetType: url.searchParams.get('targetType'),
      page: url.searchParams.get('page'),
      pageSize: url.searchParams.get('pageSize'),
    });
    sendJson(res, 200, { ok: true, ...result });
  }),

  'admin-service-events': handleApi(['GET'], async (req, res) => {
    await requireAdmin(req, 'audit:read');
    const url = parseUrl(req);
    const result = await listServiceEvents({
      severity: url.searchParams.get('severity'),
      category: url.searchParams.get('category'),
      page: url.searchParams.get('page'),
      pageSize: url.searchParams.get('pageSize'),
    });
    sendJson(res, 200, { ok: true, ...result });
  }),
};

module.exports = async function unifiedApi(req, res) {
  const route = routes[requestPath(req)];
  if (!route) {
    return sendJson(res, 404, {
      ok: false,
      error: '接口不存在',
    });
  }
  return route(req, res);
};
