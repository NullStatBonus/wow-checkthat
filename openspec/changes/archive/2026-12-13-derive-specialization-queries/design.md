## Context

The specialization query returns an ID distinct from the tab index. Some names are redacted and captures can span builds.

## Goals / Non-Goals

Answer lookups backed by active tabs and exact captured IDs. Additional inspection and gender variants remain outside the available evidence (#547).

## Decisions

Use the existing tab lookup before a per-client reverse index over measured returns. Only current-build rows with positive numeric IDs qualify. Keep literal string fields only. Reuse the group role conversion for specialization enums.

## Risks / Trade-offs

Derived answers count as models. Unknown roles have no LFGRole equivalent. Stale rows leave gaps until new evidence arrives.
