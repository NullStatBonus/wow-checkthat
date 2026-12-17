## ADDED Requirements

### Requirement: Inventory and viewer controls preserve client state

Level 9 SHALL model supported bag, stat, cooldown viewer and command callbacks according to the active client surface.

#### Scenario: Reuse a friend row without an ID

- **WHEN** Era checks summon eligibility before a row has a friend ID
- **THEN** it returns false for both visibility and enablement without querying a friend

#### Scenario: Inspect damage without a slot

- **WHEN** Forever calculates a damage range without a weapon inventory type
- **THEN** the call fails

#### Scenario: Guard an existing target marker

- **WHEN** a marker command uses the tilde prefix on a marked target
- **THEN** the existing marker remains unchanged

#### Scenario: Apply bar options to an icon viewer

- **WHEN** a non-bar viewer receives the inherited empty bar settings hooks
- **THEN** the hooks leave its layout unchanged and receive no modeled credit
