## ADDED Requirements

### Requirement: Focused Forever collection
The 71346 refresh SHALL run only explicitly selected groups and SHALL preserve existing observations when a reader fails.

#### Scenario: Batch interrupted
- **WHEN** a manual batch stops or the character key changes
- **THEN** pending callbacks stop taking readings and completed observations remain available

#### Scenario: Background observation
- **WHEN** the tester turns on the focused watch
- **THEN** the probe listens only to selected scenes until disabled or reloaded

#### Scenario: Consecutive loot windows
- **WHEN** a complete nonempty loot window is followed by another close
- **THEN** the watch preserves the opening observations and event order from the first complete window

#### Scenario: Loot evidence is incomplete
- **WHEN** Forever 71346 supplies a close without matching opening events
- **THEN** the verifier rejects the group even if the bundle contains historical openings
