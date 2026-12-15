## Context
Both character login screens read three fields. Neither in-game census measured the returned data.

## Goals
Exercise both branches without handling actual account data or granting login access.

## Decisions
Require an enabled kiosk and explicit boolean. Reject invalid flags before replacing the snapshot. Mark both configured branches as chosen. Preserve missing-call diagnostics when unconfigured or called with arguments.

## Risks
The source establishes how the login screen consumes the result. It cannot prove in-game availability.

## Non-Goals
No login operations or live account collection. Live parity assessment remains under #494.
