## Context
Both censuses include local preference calls. CTProbe reports finder access disabled on Era.
## Goals
Round-trip supplied preferences independently of matchmaking.
## Decisions
Reuse the Forever maps and output-table logic. Require explicit Era maps to avoid guessing idle behavior.
## Risks
The stock shared caller supplies signatures only. Native persistence is unmeasured.
## Non-Goals
Queue activation, membership and server results remain outside this change (#547).
