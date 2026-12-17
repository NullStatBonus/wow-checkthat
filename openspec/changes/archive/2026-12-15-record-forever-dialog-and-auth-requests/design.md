## Context
The Forever census includes both dialog calls and restricted Discord refresh. No measured responses exist.

## Goals
Distinguish valid fixture requests from wrong arguments without changing account or dialog state.

## Decisions
Require exact indices from the fixture. Preserve unresolved reports for unknown instances and default reporting for unsupported refreshes.

## Risks
Request traces cannot establish live permissions or UI behavior.

## Non-Goals
Live service outcomes and restriction checks remain unverified under #547.
