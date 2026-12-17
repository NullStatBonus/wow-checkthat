## Context
Historical UI callers supply signatures for functions present in the pinned censuses.

## Goals
Reuse existing state. Keep request traces independent of service outcomes.

## Decisions
Use one catalog reader for scenario and flex lists. Copy tier spells. Require explicit counts for Era rewards.

## Risks
Callers do not establish native availability or additional returns.

## Non-Goals
Server results and unverified battleground points remain outside this change under #547.
