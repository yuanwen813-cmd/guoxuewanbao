const crypto = require('crypto');
const fs = require('node:fs');
const path = require('node:path');
const { HttpError } = require('./response');
const {
  completeAiReportFollowup,
  createAiReportFollowupDebit,
  getAiReportContextForUser,
  getAiReportFollowupForUser,
  getWallet,
  listAiReportFollowups,
  refundAiReportFollowup,
} = require('./walletService');
const { recordServiceEventQuietly } = require('./monitoringService');
const { callDoubao, getDoubaoConfig } = require('./doubaoClient');

// 100 legacy units = 1 point.
const FOLLOWUP_PRICE_CENTS = 100;
const FOLLOWUP_MAX_PER_REPORT = 10;
const FOLLOWUP_QUESTION_MAX_CHARS = 300;
const FOLLOWUP_HISTORY_ROUNDS = 3;
const SOURCE_MAX_CHARS = 9000;
const REPORT_MAX_CHARS = 9000;
const HISTORY_ANSWER_MAX_CHARS = 1500;
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function followupPolicy() {
  return {
    priceCents: FOLLOWUP_PRICE_CENTS,
    pricePoints: FOLLOWUP_PRICE_CENTS / 100,
    maxCount: FOLLOWUP_MAX_PER_REPORT,
    questionMaxChars: FOLLOWUP_QUESTION_MAX_CHARS,
  };
}

function getFollowupSystemPrompt() {
  return fs.readFileSync(
    path.join(__dirname, 'prompts/ai_report_followup_context.md'), 'utf8',
  ).trim();
}

function clip(value, maxChars) {
  const text = String(value || '').trim();
  return text.length <= maxChars ? text : `${text.slice(0, maxChars)}\n……（以下内容已省略）`;
}

function normalizeQuestion(value) {
  const question = String(typeof value === 'string' ? value : '')
    .replace(/\r\n?/g, '\n')
    .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, '')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
  if (!question) throw new HttpError(400, '请输入想追问的问题');
  if ([...question].length > FOLLOWUP_QUESTION_MAX_CHARS) {
    throw new HttpError(413, `追问内容请控制在 ${FOLLOWUP_QUESTION_MAX_CHARS} 字以内`);
  }
  return question;
}

function buildFollowupUserPrompt({ report, history, question }) {
  const sections = [
    '【原始资料与解析请求】',
    clip(report.prompt_snapshot, SOURCE_MAX_CHARS) || '（原始资料不可用，请仅依据已生成的解析作答）',
    '',
    '【已生成的解析】',
    clip(report.result_text, REPORT_MAX_CHARS),
  ];
  const previous = history
    .filter((item) => item.status === 'completed' && item.answer)
    .slice(-FOLLOWUP_HISTORY_ROUNDS);
  if (previous.length) {
    sections.push('', '【此前的追问与回答】');
    previous.forEach((item, index) => {
      sections.push(`追问${index + 1}：${item.question}`);
      sections.push(`回答${index + 1}：${clip(item.answer, HISTORY_ANSWER_MAX_CHARS)}`);
    });
  }
  sections.push('', '【本次追问】', question, '', '请针对本次追问作答。');
  return sections.join('\n');
}

async function listFollowups({ userId, reportId, dependencies = {} }) {
  if (!reportId || !UUID_PATTERN.test(reportId)) throw new HttpError(400, '报告标识无效');
  const items = await (dependencies.listAiReportFollowups || listAiReportFollowups)({
    userId, orderId: reportId,
  });
  return {
    items,
    usedCount: items.filter((item) => item.status !== 'refunded').length,
    ...followupPolicy(),
  };
}

async function askFollowup({ userId, body = {}, dependencies = {} }) {
  const getReport = dependencies.getAiReportContextForUser || getAiReportContextForUser;
  const listHistory = dependencies.listAiReportFollowups || listAiReportFollowups;
  const debit = dependencies.createAiReportFollowupDebit || createAiReportFollowupDebit;
  const complete = dependencies.completeAiReportFollowup || completeAiReportFollowup;
  const refund = dependencies.refundAiReportFollowup || refundAiReportFollowup;
  const requestAi = dependencies.callDoubao || callDoubao;
  const recordEvent = dependencies.recordServiceEventQuietly || recordServiceEventQuietly;
  const policy = followupPolicy();

  const reportId = String(body.reportId || '');
  if (!UUID_PATTERN.test(reportId)) throw new HttpError(400, '报告标识无效');
  if (body.requestId != null && !UUID_PATTERN.test(String(body.requestId))) {
    throw new HttpError(400, '请求标识无效');
  }
  // Cached Web pages and older APKs must not silently charge a new price.
  if (body.expectedPointsCenti !== policy.priceCents) {
    throw new HttpError(409, `每次追问需 ${policy.pricePoints} 积分，请刷新页面或更新应用后确认（本次未扣积分）`);
  }
  const question = normalizeQuestion(body.question);
  const requestId = body.requestId || crypto.randomUUID();

  const report = await getReport({ userId, orderId: reportId });
  if (report.status !== 'completed' || !String(report.result_text || '').trim()) {
    throw new HttpError(409, '解析尚未完成，完成后才能追问');
  }
  const config = dependencies.callDoubao ? undefined : getDoubaoConfig();
  const history = await listHistory({ userId, orderId: reportId });

  const debited = await debit({
    userId,
    orderId: reportId,
    question,
    priceCents: policy.priceCents,
    maxCount: policy.maxCount,
    requestId,
  });
  if (debited.alreadyPending) {
    if (debited.followup.status === 'refunded') {
      throw new HttpError(409, '这次追问已失败并退回积分，请重新提交', {
        wallet: debited.wallet, followup: debited.followup, followupRefunded: true,
      });
    }
    return {
      pending: debited.followup.status !== 'completed',
      followup: debited.followup,
      wallet: debited.wallet,
      usedCount: debited.usedCount,
      alreadyPending: true,
      ...policy,
    };
  }

  const followupId = debited.followup.id;
  let ai;
  try {
    ai = await requestAi({
      systemPrompt: getFollowupSystemPrompt(),
      userPrompt: buildFollowupUserPrompt({ report, history, question }),
      config,
    });
    if (!String(ai?.answer || '').trim()) throw new HttpError(424, 'AI 服务未返回有效内容');
  } catch (error) {
    const refunded = await refund({
      followupId,
      errorMessage: error.message || 'AI 调用失败，积分已自动退回',
      model: config?.model || null,
    });
    if (refunded.followup.status === 'completed') {
      return {
        pending: false, followup: refunded.followup, wallet: refunded.wallet,
        usedCount: debited.usedCount, alreadyPending: true, ...policy,
      };
    }
    recordEvent({
      category: 'ai',
      eventType: 'ai_followup_refunded',
      severity: 'error',
      message: 'AI 追问失败，积分已自动退回',
      userId,
      context: { reportId, followupId, statusCode: error.statusCode || 500 },
    });
    const timeout = String(error.message || '').includes('超时');
    const statusCode = error.statusCode && error.statusCode < 500 ? error.statusCode : 502;
    throw new HttpError(statusCode, timeout
      ? 'AI 回答超时，本次追问的积分已自动退回，请稍后重试'
      : error.details?.deliveryReason === 'refusal_only'
        ? 'AI 暂时无法回答这个问题，本次积分已退回，可以换个问法再试'
        : 'AI 回答失败，本次追问的积分已自动退回，请稍后重试', {
      wallet: refunded.wallet,
      followup: refunded.followup,
      followupRefunded: true,
    });
  }

  // Retry only the idempotent settlement, never the AI request or the debit.
  let settled;
  for (let attempt = 0; attempt < 2 && !settled; attempt += 1) {
    try {
      settled = await complete({
        followupId, answer: ai.answer, model: ai.model, usage: ai.usage,
      });
    } catch (_) {
      try {
        const current = await (dependencies.getAiReportFollowupForUser
          || getAiReportFollowupForUser)({ userId, followupId });
        if (current.status !== 'generating') {
          let wallet = debited.wallet;
          try { wallet = await (dependencies.getWallet || getWallet)(userId); } catch (_) { /* refreshed later */ }
          settled = { followup: current, wallet };
        }
      } catch (_) { /* An unavailable database is not proof of failure. */ }
    }
  }
  if (!settled) {
    recordEvent({
      category: 'ai', eventType: 'ai_followup_settlement_uncertain', severity: 'error',
      message: 'AI 追问保存状态待核对，未执行盲目退款', userId,
      context: { reportId, followupId },
    });
    return {
      pending: true, followup: debited.followup, wallet: debited.wallet,
      usedCount: debited.usedCount, alreadyPending: false, ...policy,
    };
  }
  if (settled.followup.status === 'refunded') {
    throw new HttpError(409, '本次追问已结束并退回积分，请重新提交', {
      wallet: settled.wallet, followup: settled.followup, followupRefunded: true,
    });
  }
  return {
    pending: false,
    followup: settled.followup,
    wallet: settled.wallet,
    usedCount: debited.usedCount,
    alreadyPending: false,
    ...policy,
  };
}

module.exports = {
  FOLLOWUP_MAX_PER_REPORT,
  FOLLOWUP_PRICE_CENTS,
  FOLLOWUP_QUESTION_MAX_CHARS,
  askFollowup,
  buildFollowupUserPrompt,
  followupPolicy,
  getFollowupSystemPrompt,
  listFollowups,
  normalizeQuestion,
};
