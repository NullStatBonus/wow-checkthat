## Context
Both pinned clients define the payloads and the spell widget consumes them.
## Goals
Exercise existing listeners without adding absent APIs.
## Decisions
Validate complete maps before replacement. Compare in enum order. Reuse Forever state for its getters.
## Risks
Snapshot order is deterministic for tests. Live timing is unknown.
## Non-Goals
Native rendering and live event timing remain unmeasured (#545).
