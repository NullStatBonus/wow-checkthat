## ADDED Requirements

### Requirement: Exercise character updates in an addon
Each client SHALL pass the four character controls with simulator-generated events and detect each isolated regression at the expected label assertion.

#### Scenario: Equipment slot becomes empty
- **WHEN** an item is equipped, an unrelated slot changes and the first item is removed
- **THEN** the original slot label stays accurate and retaining its prior item fails the final check

#### Scenario: Primary profession has a sparse skill index
- **WHEN** the primary profession refers to skill index six
- **THEN** reading skill index one fails the profession check and the clean label clears when the profession is removed

#### Scenario: Talent points are pending
- **WHEN** two points are spent and one is pending
- **THEN** displaying the pending amount fails the committed points check and applying the point updates the clean label

#### Scenario: Target aura update follows the player update
- **WHEN** different buffs apply to player and target
- **THEN** the player label ignores the target update and clears after expiration
- **AND** removing the unit filter fails the player buff check
