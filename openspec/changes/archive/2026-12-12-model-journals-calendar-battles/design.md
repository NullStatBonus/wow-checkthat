## Context

The census records client names. UI callers supply signatures and usage.

## Goals / Non-Goals

Resolve shared state transitions under #647 through #650. Native event timing, server decisions, duel outcomes and report submission remain outside this batch under #547 and #647.

## Decisions

Retain client gates and existing fixture keys. Model local selection separately from server outcomes. Keep definitions available outside active battles.

## Risks / Trade-offs

Sparse fixtures cannot establish native eligibility, timing or data completeness. Document inferred behavior separately.
