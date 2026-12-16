const assert = require('node:assert/strict');
const {
  askFollowup,
  buildFollowupUserPrompt,
  getFollowupSystemPrompt,
  listFollowups,
  normalizeQuestion,
} = require('../server/aiFollowupService');
const { transactionNote } = require('../server/walletService');

const reportId = '11111111-1111-4111-8111-111111111111';
const requestId = '22222222-2222-4222-8222-222222222222';
const wallet = (cents) => ({ balanceCents: cents, pointsBalance: cents / 100 });

function harness(overrides = {}) {
  const calls = { debit: [], ai: [], complete: [], refund: [] };
  const report = {
    id: reportId,
    status: 'completed',
    prompt_snapshot: '本卦：乾为天\n动爻：九五 飞龙在天',
    result_text: '解卦为传统民俗文化内容。九五爻提示时机成熟。',
  };
  const history = overrides.history || [];
  const dependencies = {
    getAiReportContextForUser: async () => overrides.report || report,
    listAiReportFollowups: async () => history,
    createAiReportFollowupDebit: async (args) => {
      calls.debit.push(args);
      if (overrides.debit) return overrides.debit(args);
      return {
        followup: { id: 'f1', status: 'generating', question: args.question, answer: '' },
        wallet: wallet(900), alreadyPending: false, usedCount: history.length + 1,
      };
    },
    callDoubao: async (args) => {
      calls.ai.push(args);
      if (overrides.ai) return overrides.ai(args);
      return { answer: '飞龙在天指九五爻居尊位……', model: 'doubao-test', usage: {} };
    },
    completeAiReportFollowup: async (args) => {
      calls.complete.push(args);
      return {
        followup: { id: 'f1', status: 'completed', question: '为什么', answer: args.answer },
        wallet: wallet(900),
      };
    },
    refundAiReportFollowup: async (args) => {
      calls.refund.push(args);
      return { followup: { id: 'f1', status: 'refunded' }, wallet: wallet(1000) };
    },
    recordServiceEventQuietly: () => {},
  };
  return { calls, dependencies };
}

const body = (extra = {}) => ({
  reportId, requestId, question: '  九五爻为什么说时机成熟？ ', expectedPointsCenti: 100, ...extra,
});

async function main() {
  // Input validation never debits.
  assert.throws(() => normalizeQuestion('   '), (e) => e.statusCode === 400);
  assert.throws(() => normalizeQuestion('问'.repeat(301)), (e) => e.statusCode === 413);
  assert.equal(normalizeQuestion('问'.repeat(300)).length, 300);
  {
    const { calls, dependencies } = harness();
    await assert.rejects(askFollowup({ userId: 'u', body: body({ expectedPointsCenti: 200 }), dependencies }),
      (e) => e.statusCode === 409 && e.message.includes('1 积分'));
    await assert.rejects(askFollowup({ userId: 'u', body: body({ reportId: 'bad' }), dependencies }),
      (e) => e.statusCode === 400);
    assert.equal(calls.debit.length, 0);
  }
  {
    const { calls, dependencies } = harness({ report: { status: 'generating', result_text: '' } });
    await assert.rejects(askFollowup({ userId: 'u', body: body(), dependencies }), (e) => e.statusCode === 409);
    assert.equal(calls.debit.length, 0);
  }

  // Success: 1 point, limit 10, trimmed question, report context in the prompt.
  {
    const history = [
      { status: 'completed', question: '旧问1', answer: '旧答1' },
      { status: 'refunded', question: '失败问', answer: '' },
      { status: 'completed', question: '旧问2', answer: '旧答2' },
    ];
    const { calls, dependencies } = harness({ history });
    const result = await askFollowup({ userId: 'u', body: body(), dependencies });
    assert.equal(result.pending, false);
    assert.equal(result.followup.status, 'completed');
    assert.equal(calls.debit[0].priceCents, 100);
    assert.equal(calls.debit[0].maxCount, 10);
    assert.equal(calls.debit[0].question, '九五爻为什么说时机成熟？');
    assert.equal(calls.debit[0].requestId, requestId);
    const prompt = calls.ai[0].userPrompt;
    assert.match(prompt, /乾为天/);
    assert.match(prompt, /九五爻提示时机成熟/);
    assert.match(prompt, /旧问2/);
    assert.doesNotMatch(prompt, /失败问/);
    assert.match(prompt, /【本次追问】\n九五爻为什么说时机成熟？/);
    assert.match(calls.ai[0].systemPrompt, /追问/);
    assert.equal(calls.refund.length, 0);
  }

  // AI failure refunds exactly once and reports it to the client.
  {
    const { calls, dependencies } = harness({
      ai: async () => { const e = new Error('AI 解析超时，请稍后重试'); e.statusCode = 504; throw e; },
    });
    await assert.rejects(askFollowup({ userId: 'u', body: body(), dependencies }), (e) =>
      e.statusCode === 502 && e.details.followupRefunded === true
      && e.details.wallet.balanceCents === 1000 && e.message.includes('超时'));
    assert.equal(calls.refund.length, 1);
    assert.equal(calls.complete.length, 0);
  }

  // Same request retried: no second AI call or debit side effects.
  {
    const { calls, dependencies } = harness({
      debit: async () => ({
        followup: { id: 'f1', status: 'completed', question: 'q', answer: '已回答' },
        wallet: wallet(900), alreadyPending: true, usedCount: 4,
      }),
    });
    const result = await askFollowup({ userId: 'u', body: body(), dependencies });
    assert.equal(result.alreadyPending, true);
    assert.equal(result.followup.answer, '已回答');
    assert.equal(calls.ai.length, 0);
  }

  // Settlement uncertainty never triggers a blind refund.
  {
    const { calls, dependencies } = harness();
    dependencies.completeAiReportFollowup = async () => { throw new Error('db down'); };
    dependencies.getAiReportFollowupForUser = async () => { throw new Error('db down'); };
    const result = await askFollowup({ userId: 'u', body: body(), dependencies });
    assert.equal(result.pending, true);
    assert.equal(calls.refund.length, 0);
  }

  // Thread listing excludes refunded rows from the used count.
  {
    const thread = await listFollowups({
      userId: 'u', reportId,
      dependencies: { listAiReportFollowups: async () => [
        { status: 'completed' }, { status: 'refunded' }, { status: 'generating' },
      ] },
    });
    assert.equal(thread.usedCount, 2);
    assert.equal(thread.maxCount, 10);
    assert.equal(thread.priceCents, 100);
  }

  // Prompt clipping keeps requests bounded.
  const longPrompt = buildFollowupUserPrompt({
    report: { prompt_snapshot: '资'.repeat(20000), result_text: '析'.repeat(20000) },
    history: [], question: '问',
  });
  assert.ok(longPrompt.length < 19000);
  assert.ok(getFollowupSystemPrompt().length > 50);

  assert.equal(transactionNote({ type: 'ai_debit', ref_type: 'ai_report_followup' }), 'AI 追问扣积分');
  assert.equal(transactionNote({ type: 'ai_refund', ref_type: 'ai_report_followup' }), 'AI 追问失败退积分');
  assert.equal(transactionNote({ type: 'ai_debit', ref_type: 'ai_report_order' }), 'AI 解析扣积分');

  console.log('AI_FOLLOWUP_TEST_PASSED: 1 point, 10 per report, validation, context, refund, idempotent retry and uncertain settlement');
}

main().catch((error) => { console.error(error); process.exitCode = 1; });
