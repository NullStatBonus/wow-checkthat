## ADDED Requirements

### Requirement: Forever legacy critter summon errors
Level 9 on Forever SHALL queue the supplied UI error on a legacy critter summon without changing the summoned companion.

#### Scenario: Explicit error fixture
- **WHEN** SummonRandomCritter runs with a configured petJournal.legacySummonError
- **THEN** UI_ERROR_MESSAGE delivers the supplied numeric type and string message once and the summoned GUID stays unchanged

#### Scenario: Unknown error
- **WHEN** the journal has no legacy summon error
- **THEN** the call reports a default and sends no invented error
