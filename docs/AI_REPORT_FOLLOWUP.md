# AI 解析追问（Follow-up Q&A）

用户在 AI 解析完成后，可以围绕**本次卦象/命盘和解析内容**向 AI 追问，帮助理解解析中不懂的地方。

## 规则

| 项目 | 规则 |
|---|---|
| 适用范围 | 所有已完成的 AI 解析（问事/每日卦/八字/紫微/铁板） |
| 价格 | 每次追问 1 积分（`price_cents = 100`），首次也收费 |
| 次数上限 | 每份解析最多 10 次（已退款的不计入） |
| 问题长度 | 不超过 300 字 |
| 模型 | 豆包 2.x（`ARK_MODEL_ID`，与解析一致，Vercel 同步调用） |
| 失败处理 | 调用失败/超时/拒答自动退回积分；服务被中断超过 10 分钟仍未完成的追问自动退款 |
| 并发 | 同一份解析同一时间只允许一个追问在回答中 |
| 幂等 | 客户端为每个问题生成 `requestId`，网络重试不会重复扣费 |

上下文 = 原始资料快照（`prompt_snapshot`，截断 9000 字）+ 已生成解析（截断 9000 字）+ 最近 3 轮问答（每条回答截断 1500 字）+ 本次问题。
系统提示词：[`server/prompts/ai_report_followup_context.md`](../server/prompts/ai_report_followup_context.md)，限定只解释本次解析，新的问题建议重新起卦。

## 部署步骤

1. 在 Supabase SQL Editor 执行 `supabase/ai_report_followup_migration.sql`（可重复执行，不改动现有余额与订单）。
2. 部署 Vercel（新增 `server/aiFollowupService.js` 与提示词文件，`vercel.json` 已包含 `server/prompts/**`）。
3. 发布新版 Web / APK。旧版客户端不显示追问区，不受影响。

> 未执行迁移前，追问接口返回 503，前端显示"追问记录读取失败"，不会扣积分；解析本身不受影响。

## 接口

- `GET /api/ai-report-followups?reportId=` → `{ items, usedCount, maxCount, priceCents, questionMaxChars }`
- `POST /api/ai-report-followup-ask` `{ reportId, question, requestId, expectedPointsCenti: 100 }`
  → `{ followup, wallet, usedCount, maxCount, pending }`
  - 402 积分不足；409 次数用完/上一个追问回答中/价格变动/解析未完成；失败退款时返回 `refunded: true` 与最新 `wallet`。
  - 限流：每用户 10 分钟 30 次。

## 数据与账务

- 新表 `ai_report_followups`（RLS 开启，仅 service_role 访问）。
- 扣费/退款写入 `wallet_transactions`：`type = ai_debit / ai_refund`，`ref_type = ai_report_followup`，积分流水显示"AI 追问扣积分 / AI 追问失败退积分"；`points_transactions` 自动记为 `ANALYSIS_COST / REFUND`。
- `ai_call_logs` 记录每次调用的模型与 token 用量（挂在原解析订单下）。
- 注销账号时清空追问问题与回答，保留财务记录；个人数据导出新增 `aiFollowups`。
- 管理后台"AI 报告详情"中新增 `followups` 字段（含问答、模型、token）。

## 测试

```bash
node test/server_ai_followup_test.js
PGLITE_MODULE_PATH=<pglite 目录> node test/server_followup_sql_test.js
flutter test test/features/ai_reports/ai_report_followup_test.dart
```
