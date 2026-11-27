# Retry decision review

## Purpose

Store a decision once so a retry can read it back.

## Design Rationale

### RATIONALE-001 · Keep one lock

Concurrent calls observe the same saved decision.

### RATIONALE-002 · Preserve the submitted decision

A retry can read the original response.

### RATIONALE-003 · Provide recovery

If the decision is missing, report it without writing a replacement.

## Structured Behavioral Pseudocode

```text
Review
  start(request: Request) -> Decision
    BLOCK-001 | 在锁内检查历史 | Rationale RATIONALE-001
    with request lock
      Load or create the decision.
```

```text
Review
  save(decision: Decision) -> Result
    BLOCK-002 | Save the response | Rationale RATIONALE-002
    在决定中保存请求摘要。
    Return the persisted decision.
```

```text
Review
  recover(request: Request) -> Result
    BLOCK-003 | Recover the previous decision | Rationale RATIONALE-003
    Find the saved decision by request.
    Return the decision or report it missing.
```
