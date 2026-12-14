## ADDED Requirements

### Requirement: Match, pet and sound fixture results
Level 9 SHALL read duel, pet and score details from their existing records and sound kit counts from fixtures.

#### Scenario: Cancel a duel on Era
- **WHEN** a challenger withdraws or the pending duel is cancelled
- **THEN** the old challenger identity is no longer returned

#### Scenario: Sort a Forever scoreboard
- **WHEN** a score column is selected while a faction filter is active
- **THEN** the filtered view uses the same ordering as the full scoreboard

#### Scenario: Confirm an Era pet reset
- **WHEN** a pending reset is affordable and the trainer is in range
- **THEN** the fee is charged once and pet commands remain
