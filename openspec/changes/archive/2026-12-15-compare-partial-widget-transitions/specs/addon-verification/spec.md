## ADDED Requirements

### Requirement: Partial widget transitions
W23 replay SHALL check the initial text of a bare font string and the success and final position of the cursor setter separately from full transition credit.

#### Scenario: Captured cursor results
- **WHEN** a full EditBox sequence sets text and later sets the cursor position
- **THEN** the probe records intermediate cursor positions after each intervening setter and replay checks each available observation

#### Scenario: Older observation
- **WHEN** a historical scan lacks intermediate positions
- **THEN** replay checks the final cursor setter result without inferring the missing transitions
