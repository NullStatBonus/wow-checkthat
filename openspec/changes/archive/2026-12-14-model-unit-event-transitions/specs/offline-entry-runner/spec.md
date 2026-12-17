## ADDED Requirements
### Requirement: Unit and action transitions
Level 9 SHALL publish movement, model, phase, power bar, vehicle, action bar, spell charge and timer changes from fixture state.

#### Scenario: Repeat a movement and timer snapshot
- **WHEN** identical moving and breath timer state is supplied twice
- **THEN** only the first snapshot starts movement and the timer

#### Scenario: Quiet cast failure
- **WHEN** a current cast ends with failed_quiet
- **THEN** the unit receives the quiet failure callback and stop with the original IDs

#### Scenario: Era death history
- **WHEN** the player dies with unrestricted Era combat log access
- **THEN** the common death entry is readable during the unfiltered callback and matching enabled filters receive it

### Requirement: Item, notification and PvP fixtures
Level 9 SHALL use active item locations, merchant rows, player class and PvP state to answer related queries and emit native feedback events.

#### Scenario: Check preferred armor
- **WHEN** the player class changes while a bag item stays in place
- **THEN** the preference query uses the new class

#### Scenario: Notify money loot
- **WHEN** a loot money notification arrives
- **THEN** the player receives a formatted message without a balance change

#### Scenario: Report an inactive teammate
- **WHEN** a battleground player reports a roster member
- **THEN** the simulation records the requested GUID without deciding the result
