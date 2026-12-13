## ADDED Requirements

### Requirement: Level 9 shared UI refresh
The runner SHALL use client quality keys and keep simulated control updates local to their receivers in both offline modes.

#### Scenario: Forever palette refresh
- **WHEN** an item quality override changes and the palette refreshes
- **THEN** related colors reflect that change and the default stays available

#### Scenario: Shared controls change state
- **WHEN** an addon refreshes community rows, world quest pins or bag controls
- **THEN** the controls reflect current fixture state and visibility

#### Scenario: Forever bank selection
- **WHEN** the selected bank tab changes
- **THEN** paging and prompts use the selected tab
