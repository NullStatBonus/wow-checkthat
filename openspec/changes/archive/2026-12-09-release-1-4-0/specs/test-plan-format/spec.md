# Spec Delta

## ADDED Requirements

### Requirement: Single-item action and expect lists are valid
`Plan.lua` and `schema/test-plan.schema.json` SHALL accept a 1-to-6 item list for `action.text` and `expect` (`Plan.LIST_MIN = 1`), and `ct compile` SHALL stamp `needs: 5` when a plan uses a 1-item list.

#### Scenario: One-item action list
- **WHEN** a step sets `action.text` to a one-item list `["Press Run."]`
- **THEN** validation accepts it and compilation stamps `needs: 5`

### Requirement: Background steps settle across the whole run
A step MAY set `background: true` when `auto: true` is set (`Plan.REV = 5`). A background step SHALL NOT have `setup`, `call`, or `reload`, and any absence check on it SHALL use `scope: run`. `ct compile` SHALL stamp `needs: 5`.

#### Scenario: Valid background step
- **WHEN** an `auto: true` step sets `background: true` with a `scope: run` log assertion
- **THEN** validation accepts it and compilation stamps `needs: 5`

#### Scenario: Background step with setup rejected
- **WHEN** a `background: true` step sets `setup`
- **THEN** validation rejects it

### Requirement: Plan revision 5 adds read-only UI, CVar, tooltip, and taint probes
`Plan.PROBES` and `schema/test-plan.schema.json` SHALL support `frame-rect`, `frame-overlap`, `frame-alpha`, `frame-strata`, `frame-texture`, `frame-enabled`, `cvar-value`, `tooltip-line`, and `is-secure` (`Plan.REV = 5`). `ct compile` SHALL stamp `needs: 5` when any of these probes is used. `chat-line` SHALL NOT be added.

#### Scenario: Frame-alpha probe validates and stamps needs 5
- **WHEN** a step uses a `state` assertion with `probe: frame-alpha`
- **THEN** validation accepts it and compilation stamps `needs: 5`

### Requirement: Expect items may declare their proof source
An `expect` item MAY declare `proof: check` or `proof: player` (or a mapping `{ text, proof }`), which `ct compile` SHALL strip to plain strings before encoding. When `purpose` is set and every `expect` item declares `proof: check`, `ct.py validate` SHALL require `auto: true`.

#### Scenario: All expect lines proved by checks on manual step
- **WHEN** a plan with `purpose: feature` has a manual step whose every `expect` line sets `proof: check`
- **THEN** `ct.py validate` reports an error requiring `auto: true`

### Requirement: Replay flags manual steps whose assertions are already met
`ct.py replay-flow` and `tests/replay_plan.lua` SHALL report any manual step whose required assertions were already all met when the player pressed Pass, and SHALL exit 1 when the plan declares `purpose` and the step has no `notes` explaining the human check.

#### Scenario: Manual step with all assertions met
- **WHEN** `ct.py replay-flow` runs on a plan with `purpose: feature` containing a manual step whose required assertions all pass without `notes`
- **THEN** `replay-flow` names the step and exits 1
