## Context
Both builds expose the four functions. The API reference restricts calls to secure code.
## Goals
Detect invalid addon calls during loading and hooks, including outside combat.
## Decisions
Use the existing simulated execution path and blocked-action list. Preserve combat-only diagnostics. Secure calls keep unresolved reporting.
## Risks
Caller classification approximates game execution. Native event choice and ownership remain unknown.
## Non-Goals
No movement, transport or live action simulation (#547). Separate Forever startup color taint is tracked in #866.
