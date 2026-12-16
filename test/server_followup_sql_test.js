// Optional offline PostgreSQL test. Set PGLITE_MODULE_PATH to an installed
// @electric-sql/pglite directory; no production credentials are read.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require(process.env.PGLITE_MODULE_PATH || '@electric-sql/pglite');
const read = (name) => fs.readFileSync(path.join(__dirname, '../supabase', name), 'utf8');

async function main() {
  const db = new PGlite();
  const value = async (sql, args = []) => (await db.query(sql, args)).rows[0].value;
  const uuid = () => value('select gen_random_uuid() as value');
  const balance = (user) => value('select balance_cents::integer as value from wallets where user_id=$1', [user]);
  const ask = (user, report, question, requestId) => value(
    'select create_ai_report_followup_once($1,$2,$3,100,10,$4) as value',
    [user, report, question, requestId]);
  try {
    await db.exec('create role anon; create role authenticated; create role service_role;');
    await db.exec(read('schema.sql').replace('create extension if not exists pgcrypto;', ''));
    for (const name of ['ai_report_jobs.sql', 'points_migration.sql',
      'ai_report_settlement_guard_migration.sql']) await db.exec(read(name));
    const migration = read('ai_report_followup_migration.sql');
    await db.exec(migration);
    await db.exec(migration);

    const user = await value('insert into app_users(auth_user_id) values(gen_random_uuid()) returning id as value');
    const other = await value('insert into app_users(auth_user_id) values(gen_random_uuid()) returning id as value');
    await db.query('insert into wallets(user_id,balance_cents) values($1,1500),($2,50)', [user, other]);
    const report = await value(`insert into ai_report_orders(user_id,product_id,report_type,price_cents,status,prompt_snapshot,result_text)
      values($1,'question_brief_1','question_brief',200,'completed','本卦','九五提示') returning id as value`, [user]);
    const generating = await value(`insert into ai_report_orders(user_id,product_id,report_type,price_cents,status)
      values($1,'question_brief_1','question_brief',200,'generating') returning id as value`, [user]);

    await assert.rejects(ask(user, generating, '问', await uuid()), /AI_REPORT_NOT_COMPLETED/);
    await assert.rejects(ask(other, report, '问', await uuid()), /AI_REPORT_NOT_FOUND/);
    await assert.rejects(ask(user, report, '   ', await uuid()), /AI_FOLLOWUP_EMPTY_QUESTION/);
    assert.equal(await balance(user), 1500);

    // Debit 1 point; retry of the same request is idempotent.
    const firstRequest = await uuid();
    const first = await ask(user, report, '第一问', firstRequest);
    assert.equal(first.already_pending, false);
    assert.equal(first.used_count, 1);
    assert.equal(await balance(user), 1400);
    const retry = await ask(user, report, '第一问', firstRequest);
    assert.equal(retry.already_pending, true);
    assert.equal(await balance(user), 1400);
    await assert.rejects(ask(user, report, '改过的问题', firstRequest), /REQUEST_ID_CONFLICT/);

    // Only one follow-up of a report can be answered at a time.
    await assert.rejects(ask(user, report, '并发问', await uuid()), /AI_FOLLOWUP_IN_PROGRESS/);

    // Completion is final; a late refund is skipped.
    await db.query("select complete_ai_report_followup($1,'第一答','doubao-x',10,20)", [first.followup.id]);
    const late = await value("select refund_ai_report_followup($1,'late','m') as value", [first.followup.id]);
    assert.equal(late.refund_skipped, true);
    assert.equal(await balance(user), 1400);
    assert.equal(await value("select provider as value from ai_call_logs order by created_at desc limit 1"), 'volcengine');

    // Refunded follow-ups return the point and do not count toward the limit.
    const failed = await ask(user, report, '失败问', await uuid());
    assert.equal(await balance(user), 1300);
    await db.query("select refund_ai_report_followup($1,'AI 失败',null)", [failed.followup.id]);
    await db.query("select refund_ai_report_followup($1,'AI 失败',null)", [failed.followup.id]);
    assert.equal(await balance(user), 1400);
    assert.equal(await value(`select count(*)::integer as value from wallet_transactions
      where ref_type='ai_report_followup' and type='ai_refund'`), 1);
    assert.equal(await value(`select count(*)::integer as value from points_transactions
      where source='ai_report_followup'`), 3);

    // Fill up to the 10-question limit.
    for (let i = 2; i <= 10; i += 1) {
      const row = await ask(user, report, `第${i}问`, await uuid());
      assert.equal(row.used_count, i);
      await db.query("select complete_ai_report_followup($1,'答','doubao-x',null,null)", [row.followup.id]);
    }
    assert.equal(await balance(user), 500);
    await assert.rejects(ask(user, report, '第十一问', await uuid()), /AI_FOLLOWUP_LIMIT_REACHED/);
    assert.equal(await balance(user), 500);

    // Insufficient balance never inserts a follow-up.
    const otherReport = await value(`insert into ai_report_orders(user_id,product_id,report_type,price_cents,status,result_text)
      values($1,'bazi_brief_1','bazi_brief',200,'completed','命盘解析') returning id as value`, [other]);
    await assert.rejects(ask(other, otherReport, '问', await uuid()), /INSUFFICIENT_BALANCE/);
    assert.equal(await value('select count(*)::integer as value from ai_report_followups where user_id=$1', [other]), 0);

    // Abandoned generating rows are refunded by the expiry sweep.
    await db.query('update wallets set balance_cents=300 where user_id=$1', [other]);
    const stale = await ask(other, otherReport, '会超时的问题', await uuid());
    assert.equal(await balance(other), 200);
    await db.query("update ai_report_followups set created_at=now()-interval '11 minutes' where id=$1", [stale.followup.id]);
    assert.equal(await value('select expire_stale_ai_report_followups($1) as value', [other]), 1);
    assert.equal(await balance(other), 300);

    // Account deletion erases follow-up content.
    await db.query('update wallets set balance_cents=0 where user_id=$1', [other]);
    await db.query('select delete_account_data($1)', [other]);
    assert.equal(await value(`select count(*)::integer as value from ai_report_followups
      where user_id=$1 and (question is not null or answer is not null)`, [other]), 0);

    for (const role of ['anon', 'authenticated']) {
      const allowed = await value(`select has_function_privilege($1,
        'create_ai_report_followup_once(uuid,uuid,text,bigint,integer,uuid)', 'execute') as value`, [role]);
      assert.equal(allowed, false);
    }
    console.log('FOLLOWUP_SQL_TEST_PASSED: debit, idempotency, single in-flight, refund, 10 limit, balance, expiry, deletion and permissions');
  } finally {
    await db.close();
  }
}
main().catch((error) => { console.error(error.message); process.exitCode = 1; });
