-- AI 解析追问（每次 1 积分，每份解析最多 10 次）。
-- Run after schema.sql, points_migration.sql and
-- ai_report_settlement_guard_migration.sql. Safe to run repeatedly.
-- No existing balances, prices, reports or payment records are changed.
begin;

-- Follow-up debits reuse ai_debit / ai_refund (so points_transactions keeps
-- classifying them as ANALYSIS_COST / REFUND) with a dedicated ref_type.
do $$
declare
  v_name text;
begin
  for v_name in
    select c.conname from pg_constraint c
    where c.conrelid = 'public.wallet_transactions'::regclass
      and c.contype = 'c'
      and pg_get_constraintdef(c.oid) like '%ref_type%'
  loop
    execute format('alter table public.wallet_transactions drop constraint %I', v_name);
  end loop;
end;
$$;
alter table public.wallet_transactions
  add constraint wallet_transactions_ref_type_check
  check (ref_type is null or ref_type in
    ('recharge_order', 'ai_report_order', 'admin_adjust', 'ai_report_followup'));

create table if not exists public.ai_report_followups (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.app_users(id) on delete restrict,
  report_order_id uuid not null references public.ai_report_orders(id) on delete restrict,
  request_id uuid not null,
  -- Nullable so account deletion can erase the content while keeping the
  -- financial trail.
  question text,
  answer text,
  price_cents bigint not null check (price_cents >= 0),
  status text not null default 'generating'
    check (status in ('generating', 'completed', 'refunded')),
  error_message text,
  model text,
  request_tokens integer,
  response_tokens integer,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists ai_report_followups_user_request_once
  on public.ai_report_followups(user_id, request_id);
create index if not exists ai_report_followups_report_created
  on public.ai_report_followups(report_order_id, created_at);
create index if not exists ai_report_followups_generating
  on public.ai_report_followups(user_id, created_at)
  where status = 'generating';

create or replace function public.refund_ai_report_followup(
  p_followup_id uuid,
  p_error_message text,
  p_model text
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_followup ai_report_followups%rowtype;
  v_wallet wallets%rowtype;
begin
  select * into v_followup from ai_report_followups
  where id = p_followup_id for update;
  if not found then raise exception 'AI_FOLLOWUP_NOT_FOUND'; end if;

  if v_followup.status = 'refunded' then
    select * into v_wallet from wallets where user_id = v_followup.user_id;
    return jsonb_build_object('followup', to_jsonb(v_followup),
      'wallet', to_jsonb(v_wallet), 'already_refunded', true);
  end if;
  -- A delivered answer is never refunded by a late failure path.
  if v_followup.status = 'completed' then
    select * into v_wallet from wallets where user_id = v_followup.user_id;
    return jsonb_build_object('followup', to_jsonb(v_followup),
      'wallet', to_jsonb(v_wallet), 'already_refunded', false,
      'refund_skipped', true);
  end if;

  select * into v_wallet from wallets
  where user_id = v_followup.user_id for update;
  update wallets
  set balance_cents = balance_cents + v_followup.price_cents, updated_at = now()
  where id = v_wallet.id returning * into v_wallet;

  update ai_report_followups
  set status = 'refunded', error_message = p_error_message,
      model = coalesce(p_model, model), updated_at = now()
  where id = p_followup_id returning * into v_followup;

  insert into wallet_transactions(user_id, wallet_id, type, amount_cents,
    balance_after_cents, currency, ref_type, ref_id, note)
  values (v_followup.user_id, v_wallet.id, 'ai_refund', v_followup.price_cents,
    v_wallet.balance_cents, v_wallet.currency, 'ai_report_followup',
    v_followup.id::text, 'AI 追问失败自动退款')
  on conflict (ref_type, ref_id, type) do nothing;

  insert into ai_call_logs(user_id, ai_report_order_id, provider, model,
    success, error_message)
  values (v_followup.user_id, v_followup.report_order_id, 'deepseek', p_model,
    false, p_error_message);

  return jsonb_build_object('followup', to_jsonb(v_followup),
    'wallet', to_jsonb(v_wallet), 'already_refunded', false);
end;
$$;

-- A killed serverless invocation cannot run its refund branch. The API runs
-- for at most 300 seconds, so 10 minutes is definitely abandoned.
create or replace function public.expire_stale_ai_report_followups(p_user_id uuid)
returns integer
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_id uuid;
  v_count integer := 0;
begin
  for v_id in
    select f.id from ai_report_followups f
    where (p_user_id is null or f.user_id = p_user_id)
      and f.status = 'generating'
      and f.created_at < now() - interval '10 minutes'
    order by f.created_at limit 20
  loop
    perform refund_ai_report_followup(v_id, 'AI 追问未完成，积分已自动退回', null);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

create or replace function public.create_ai_report_followup_once(
  p_user_id uuid,
  p_report_order_id uuid,
  p_question text,
  p_price_cents bigint,
  p_max_count integer,
  p_request_id uuid
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_existing ai_report_followups%rowtype;
  v_report ai_report_orders%rowtype;
  v_wallet wallets%rowtype;
  v_used integer;
  v_stale uuid;
begin
  if p_request_id is null then raise exception 'REQUEST_ID_REQUIRED'; end if;
  if coalesce(btrim(p_question, E' \t\n\r'), '') = '' then
    raise exception 'AI_FOLLOWUP_EMPTY_QUESTION';
  end if;
  if p_price_cents is null or p_price_cents < 0 then
    raise exception 'AI_FOLLOWUP_INVALID_PRICE';
  end if;
  if p_max_count is null or p_max_count < 1 or p_max_count > 50 then
    raise exception 'AI_FOLLOWUP_INVALID_LIMIT';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(
    p_user_id::text || ':followup:' || p_request_id::text, 0));
  select * into v_existing from ai_report_followups
  where user_id = p_user_id and request_id = p_request_id;
  if found then
    if v_existing.report_order_id <> p_report_order_id
        or v_existing.question is distinct from p_question then
      raise exception 'REQUEST_ID_CONFLICT';
    end if;
    select * into v_wallet from wallets where user_id = p_user_id;
    select count(*) into v_used from ai_report_followups
    where report_order_id = p_report_order_id and status <> 'refunded';
    return jsonb_build_object('followup', to_jsonb(v_existing),
      'wallet', to_jsonb(v_wallet), 'already_pending', true,
      'used_count', v_used);
  end if;

  -- The report row lock serialises all follow-ups of one report.
  select * into v_report from ai_report_orders
  where id = p_report_order_id and user_id = p_user_id for update;
  if not found then raise exception 'AI_REPORT_NOT_FOUND'; end if;
  if v_report.status <> 'completed'
      or coalesce(btrim(v_report.result_text, E' \t\n\r'), '') = '' then
    raise exception 'AI_REPORT_NOT_COMPLETED';
  end if;

  for v_stale in
    select id from ai_report_followups
    where report_order_id = p_report_order_id and status = 'generating'
      and created_at < now() - interval '10 minutes'
  loop
    perform refund_ai_report_followup(v_stale, 'AI 追问未完成，积分已自动退回', null);
  end loop;

  if exists (select 1 from ai_report_followups
      where report_order_id = p_report_order_id and status = 'generating') then
    raise exception 'AI_FOLLOWUP_IN_PROGRESS';
  end if;

  select count(*) into v_used from ai_report_followups
  where report_order_id = p_report_order_id and status <> 'refunded';
  if v_used >= p_max_count then
    raise exception 'AI_FOLLOWUP_LIMIT_REACHED';
  end if;

  select * into v_wallet from wallets where user_id = p_user_id for update;
  if not found then raise exception 'WALLET_NOT_FOUND'; end if;
  if v_wallet.balance_cents < p_price_cents then
    raise exception 'INSUFFICIENT_BALANCE';
  end if;

  insert into ai_report_followups(user_id, report_order_id, request_id,
    question, price_cents, status)
  values (p_user_id, p_report_order_id, p_request_id, p_question,
    p_price_cents, 'generating')
  returning * into v_existing;

  update wallets
  set balance_cents = balance_cents - p_price_cents, updated_at = now()
  where id = v_wallet.id returning * into v_wallet;

  insert into wallet_transactions(user_id, wallet_id, type, amount_cents,
    balance_after_cents, currency, ref_type, ref_id, note)
  values (p_user_id, v_wallet.id, 'ai_debit', -p_price_cents,
    v_wallet.balance_cents, v_wallet.currency, 'ai_report_followup',
    v_existing.id::text, 'AI 追问扣费');

  return jsonb_build_object('followup', to_jsonb(v_existing),
    'wallet', to_jsonb(v_wallet), 'already_pending', false,
    'used_count', v_used + 1);
end;
$$;

create or replace function public.complete_ai_report_followup(
  p_followup_id uuid,
  p_answer text,
  p_model text,
  p_request_tokens integer,
  p_response_tokens integer
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_followup ai_report_followups%rowtype;
  v_wallet wallets%rowtype;
begin
  select * into v_followup from ai_report_followups
  where id = p_followup_id for update;
  if not found then raise exception 'AI_FOLLOWUP_NOT_FOUND'; end if;

  if v_followup.status in ('completed', 'refunded') then
    select * into v_wallet from wallets where user_id = v_followup.user_id;
    return jsonb_build_object('followup', to_jsonb(v_followup),
      'wallet', to_jsonb(v_wallet));
  end if;
  if coalesce(btrim(p_answer, E' \t\n\r'), '') = '' then
    raise exception 'AI_FOLLOWUP_EMPTY_RESULT';
  end if;

  update ai_report_followups
  set status = 'completed', answer = p_answer, model = p_model,
      request_tokens = p_request_tokens, response_tokens = p_response_tokens,
      updated_at = now()
  where id = p_followup_id returning * into v_followup;

  insert into ai_call_logs(user_id, ai_report_order_id, provider, model,
    request_tokens, response_tokens, success)
  values (v_followup.user_id, v_followup.report_order_id, 'deepseek', p_model,
    p_request_tokens, p_response_tokens, true);

  select * into v_wallet from wallets where user_id = v_followup.user_id;
  return jsonb_build_object('followup', to_jsonb(v_followup),
    'wallet', to_jsonb(v_wallet));
end;
$$;

-- Same as schema.sql, plus erasing follow-up questions and answers.
create or replace function delete_account_data(
  p_user_id uuid
) returns jsonb
language plpgsql
security definer
as $$
declare
  v_wallet wallets%rowtype;
  v_pending_orders bigint;
begin
  select * into v_wallet
  from wallets
  where user_id = p_user_id
  for update;

  if not found then
    raise exception 'WALLET_NOT_FOUND';
  end if;
  if v_wallet.balance_cents <> 0 then
    raise exception 'WALLET_BALANCE_NOT_ZERO';
  end if;

  select count(*) into v_pending_orders
  from recharge_orders
  where user_id = p_user_id and status = 'pending';
  if v_pending_orders > 0 then
    raise exception 'PENDING_RECHARGE_EXISTS';
  end if;

  delete from user_history_records where user_id = p_user_id;
  delete from birth_profiles where user_id = p_user_id;
  delete from ai_report_feedback where user_id = p_user_id;
  delete from user_attributions where user_id = p_user_id;

  update ai_report_orders
  set input_snapshot_json = null,
      bazi_chart_json = null,
      question_result_json = null,
      prompt_snapshot = null,
      result_text = null,
      error_message = case
        when status in ('failed', 'refunded') then error_message
        else null
      end,
      updated_at = now()
  where user_id = p_user_id;

  update ai_report_followups
  set question = null,
      answer = null,
      updated_at = now()
  where user_id = p_user_id;

  update app_users
  set phone = null,
      nickname = null,
      avatar_url = null,
      status = 'disabled',
      updated_at = now()
  where id = p_user_id;

  return jsonb_build_object(
    'deleted', true,
    'financialRecordsRetained', true
  );
end;
$$;

alter table public.ai_report_followups enable row level security;
revoke all on table public.ai_report_followups from public, anon, authenticated;
grant all on table public.ai_report_followups to service_role;

revoke execute on function public.create_ai_report_followup_once(uuid, uuid, text, bigint, integer, uuid)
  from public, anon, authenticated;
revoke execute on function public.complete_ai_report_followup(uuid, text, text, integer, integer)
  from public, anon, authenticated;
revoke execute on function public.refund_ai_report_followup(uuid, text, text)
  from public, anon, authenticated;
revoke execute on function public.expire_stale_ai_report_followups(uuid)
  from public, anon, authenticated;
revoke execute on function delete_account_data(uuid) from public, anon, authenticated;

grant execute on function public.create_ai_report_followup_once(uuid, uuid, text, bigint, integer, uuid)
  to service_role;
grant execute on function public.complete_ai_report_followup(uuid, text, text, integer, integer)
  to service_role;
grant execute on function public.refund_ai_report_followup(uuid, text, text)
  to service_role;
grant execute on function public.expire_stale_ai_report_followups(uuid)
  to service_role;
grant execute on function delete_account_data(uuid) to service_role;

commit;
