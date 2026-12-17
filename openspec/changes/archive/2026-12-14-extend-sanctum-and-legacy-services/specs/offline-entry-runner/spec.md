## ADDED Requirements

### Requirement: Client service snapshots and requests
Level 9 SHALL keep achievement, cursor, inventory, browse, area, account, archaeology and covenant fixtures scoped to their client surface.

#### Scenario: History becomes available
- **WHEN** Forever first receives artifact history with existing completions
- **THEN** it emits no completion until a subsequent loaded snapshot shows a new completion for the selected artifact

#### Scenario: Sanctum snapshot changes
- **WHEN** a fixture replaces the sanctum before a queued catch-up reply
- **THEN** the obsolete reply is suppressed
