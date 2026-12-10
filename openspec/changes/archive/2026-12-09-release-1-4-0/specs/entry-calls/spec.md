# Spec Delta

## ADDED Requirements

### Requirement: API version 5 adds combat-aware step.suite and ephemeral snapshots
`CheckThat.API_VERSION` SHALL be `5`. A plan step MAY set `suite` (a list of `call` entries) executed by a frame-budgeted, combat-aware scheduler that pauses on `PLAYER_REGEN_DISABLED` and runs per-check teardown. Addons MAY publish bounded ephemeral snapshots via `CheckThat.Snapshot(addon, key, tbl)` evaluated by `snapshot` assertions without writing raw tables into saved `runs`.

#### Scenario: Suite pauses during combat
- **WHEN** a step with `suite` is running and `PLAYER_REGEN_DISABLED` fires
- **THEN** the scheduler pauses remaining suite entries until combat ends

#### Scenario: Ephemeral snapshot does not bloat saved runs
- **WHEN** an addon calls `CheckThat.Snapshot` and a `snapshot` assertion evaluates a key path
- **THEN** the assertion passes or fails with a compact outcome and no raw snapshot table is stored in `CheckThatDB.runs`
