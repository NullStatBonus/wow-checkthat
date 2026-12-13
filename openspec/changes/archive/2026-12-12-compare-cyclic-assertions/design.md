## Context
One cache entry per actual table can skip a distinct expected table through custom equality or repeatedly revisit earlier pairs.

## Goals / Non-Goals
Preserve structural comparison and report the first difference. Keep ordinary equality assertions unchanged.

## Decisions
Index the local cache by both tables. Lua table keys use identity even when a metatable implements equality. Record the pair before descending into children.

## Risks / Trade-offs
The cache holds each compared pair until the assertion returns. Tests that previously missed a real field mismatch will fail.
