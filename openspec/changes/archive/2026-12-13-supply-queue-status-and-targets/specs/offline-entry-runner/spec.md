## ADDED Requirements

### Requirement: Queue status and targeting from scenario state

At level 9 the runner SHALL expose queue, proposal, ready check, battlefield and target eligibility state on each client that supplies the relevant API.

#### Scenario: Party travel

- **WHEN** an eligible LFG party requests travel
- **THEN** the request leaves the current instance unchanged until a scenario update

#### Scenario: Battlefield port

- **WHEN** the player accepts an unexpired confirmed battlefield slot
- **THEN** only that slot becomes active and the runner signals its status change

#### Scenario: Target eligibility

- **WHEN** a unit is hidden or a pending trade enchant is cleared
- **THEN** the respective raid or item target query returns false
