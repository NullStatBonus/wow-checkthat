## Context
Both censuses contain these names. The pinned scenario UI is off track.
## Goals
Exercise addon queries independently of panel or queue access.
## Decisions
Reuse validated dungeon records. Model only the six scenario result fields used by the stock caller. Supply eligibility explicitly.
## Risks
Live results and additional fields remain unmeasured.
## Non-Goals
No panel activation, automatic eligibility, flexible raid detail tuple or undocumented scenario count (#547).
