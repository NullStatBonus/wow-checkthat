## ADDED Requirements

### Requirement: Legacy companion state follows the linked journal

Level 9 SHALL use the journal's eligibility and selection state for explicitly linked companion rows.

#### Scenario: Unusable mount

- **WHEN** an addon calls a legacy index linked to an unusable mount
- **THEN** the journal remains unchanged and no companion update is sent

#### Scenario: Dismiss a linked pet

- **WHEN** the addon dismisses a summoned critter by type
- **THEN** its update handler sees the legacy row inactive and the pet journal selection cleared

### Requirement: Client service fixtures preserve existing inputs

Level 9 SHALL support a numeric season with separate reward data and the legacy reward table on Forever.

#### Scenario: Numeric season

- **WHEN** a hook supplies a numeric season and separate rewards
- **THEN** the season query returns that number and the reward queries read the separate record
