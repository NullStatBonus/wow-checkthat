## ADDED Requirements

### Requirement: Gameplay refresh and confirmation paths
Level 9 SHALL publish changed gameplay state to listeners, distinguish incoming loot notices from inventory grants and require confirmation for merchant sales that remove an active trade timer.

#### Scenario: Merchant cancellation
- **WHEN** a player clears the cursor after the merchant requests trade timer confirmation
- **THEN** the merchant retains no purchase and the player keeps the item and money

#### Scenario: Vehicle exit
- **WHEN** a player exits a vehicle after a pitch change
- **THEN** the next player snapshot no longer contains the pitch

#### Scenario: Collection refresh
- **WHEN** several sources change collection state in one snapshot
- **THEN** the client delivers one collection refresh alongside the individual source callbacks

#### Scenario: Stable target
- **WHEN** the current target dies without a GUID change
- **THEN** the death callback fires once and an unchanged dead target does not repeat it
