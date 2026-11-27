# 部分退款入账

- Slice ID `refund-design-example`
- Design Version `v1.0`

## Purpose

让客服能对一笔已收款的付款记一笔部分退款。可退金额取决于账本里已记录的退款。同一个请求重试时，应拿到原来的结果。这份草稿以退款入账为例，演示如何在文字 Review 里逐块讨论设计。

## New Concepts & Responsibilities

- **RefundService** 接受退款请求，决定能否退款并返回结果。
- **RefundLedger** 按付款保存退款记录，提供付款锁，供服务在同一个作用域内读取、判断和写入。

## Data Structures

| 数据 | 字段与含义 |
| --- | --- |
| 请求 | `payment_id`、`request_id`、`currency` 为非空字符串。金额 `amount` 为正整数，单位是该币种的最小单位。 |
| 付款 | 含币种、是否已收款、已收款金额。 |
| 退款记录 | 保存付款 ID、请求 ID、退款金额、币种和本次记账后的可退余额。 |
| 退款结果 | 成功时给出退款记录 ID、本次退款金额及本次记账后的可退余额。失败时给出具体原因。 |

## Design Rationale

### RATIONALE-001 · 退款总额以已收款金额为上限

每笔退款在计算可退余额时先扣掉已记账的金额。比如已经收款 100、退过 30，下一笔最多退 70。

### RATIONALE-002 · 在同一把锁内检查并保存结果

两个请求如果同时读到余额 70，可能都按 70 计算。按付款持有同一把锁，直到退款写入或流程提前返回。成功结果随记录保存，同一请求重试时可以直接返回原结果。

## Structured Behavioral Pseudocode

```text
RefundService
  refund(payment_id, amount, currency, request_id) -> RefundResult
    BLOCK-001 | 核对请求字段 | Rationale —
    if payment_id 或 request_id 不是非空字符串
      return 标识无效
    if amount 不是正整数
      return 金额无效
    if currency 不是非空字符串
      return 币种无效

    BLOCK-002 | 读取付款与处理重试 | Rationale RATIONALE-002
    在 RefundLedger 的付款锁内
      payment = 读取该笔付款
      if payment 不存在
        return 付款不存在
      if payment.currency != currency
        return 币种不符
      prior = 按 payment_id 和 request_id 查询已记账退款
      if prior 存在
        if prior.amount != amount
          return 请求 ID 冲突
        else
          return prior.refund_result

      BLOCK-003 | 计算可退余额 | Rationale RATIONALE-001, RATIONALE-002
      if payment 尚未收款
        return 尚未收款
      refunded = 0
      for each 该笔付款中已记账的退款
        refunded = refunded + 该笔退款的金额
      remaining = payment.collected_amount - refunded
      if remaining <= 0
        return 可退余额已用完
      if amount > remaining
        return 超过可退余额

      BLOCK-004 | 记账并返回结果 | Rationale RATIONALE-002
      entry = RefundLedger.append_refund(
        payment_id,
        request_id,
        amount,
        currency,
        remaining - amount
      )
      if entry 表示写入失败
        return 退款未记账
      return entry.refund_result
```

```text
RefundLedger
  append_refund(payment_id, request_id, amount, currency, remaining_after) -> RefundEntry 或失败
    BLOCK-005 | 保存退款及原始结果 | Rationale RATIONALE-002
    在调用方持有的付款锁内保存退款及剩余余额
    if 保存成功
      return 新记录，包含可供重试返回的 refund_result
    return 失败，账本没有增加退款记录
```

已收款 100、已退 30 时，可退余额是 70。请求退 80 会在 `BLOCK-003` 返回，流程到此结束。请求退 50 会进入 `BLOCK-004`，记账后返回剩余 20。使用同一请求 ID 和金额重试时，`BLOCK-002` 返回那次记账保存的结果。

## Critical Invariants

- 同一付款累计退款不得超过已收款金额。
- 同一付款下，一个请求 ID 最多产生一条退款记录。
- 读取已有退款、计算余额和写入记录都在同一把付款锁内。离开该作用域时释放锁，包括提前返回的路径。
