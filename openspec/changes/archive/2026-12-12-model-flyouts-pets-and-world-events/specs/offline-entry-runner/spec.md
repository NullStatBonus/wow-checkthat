## ADDED Requirements

### Requirement: Flyout, pet and world state at level 9
Level 9 SHALL share spell overrides across flyout surfaces and resolve stable actions, summon replies and map queries against the current simulated state.

#### Scenario: A count is known without catalog IDs
- **WHEN** the Forever idle fixture has no flyout records
- **THEN** the count reflects the capture and individual IDs remain unknown

#### Scenario: An occupied stable slot becomes empty
- **WHEN** an allowed abandonment removes the picked pet
- **THEN** the slot remains unlocked and the cursor clears

#### Scenario: An invasion expires
- **WHEN** the clock reaches the supplied expiry
- **THEN** the pin and remaining time no longer appear in map queries

#### Scenario: A summon reply is recorded
- **WHEN** the player accepts or declines a pending summon
- **THEN** the prompt closes and a second answer cannot replace the recorded status
