## Context
Existing counters include test calls and all rule outcomes. Empty mock results may be intentional.

## Goals / Non-Goals
Identify accidental fallthrough. Preserve existing rule matching, explicit empty results, old offline results and the strict stub policy.

## Decisions
Use the same source attribution as measured and chosen answers. Count before returning a matched result or falling off the end of the rule list. Carry only API names and counts across the runner boundary. Retain the original mockCalls counters separately.

## Risks / Trade-offs
Tail calls can hide Lua callers. Attribution shares the existing namespace fallback and limitations. A matched rule still supplies fixture data and cannot establish live behavior. The HIGH threshold now rejects a silent miss. Authors can declare a rule that explicitly returns nothing.
