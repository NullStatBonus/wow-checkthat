## Context
The pinned Forever event contract requires a single string.
## Goals
Exercise the listener independently of player resource snapshots.
## Decisions
Use a separate transient area. A player snapshot could emit unrelated power events. All incoming-only triggers stay outside independent delivery credit.
## Risks
The documented payload does not establish live direction values.
## Non-Goals
No getter, activation or live timing claims (#494).
