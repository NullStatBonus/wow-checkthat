## Context
Era exposes both reads with finder access disabled.
## Goals
Listeners read updated values during delivery.
## Decisions
Compare ordered pools independently of queue access. Require two valid directions and an Era getter.
## Risks
Timing is simulated.
## Non-Goals
No queue activation or native timing claims (#545).
