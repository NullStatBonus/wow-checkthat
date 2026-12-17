## ADDED Requirements

### Requirement: Verify observed event sequences
When a scenario declares an eventSequence with its checks, test and verification commands SHALL require those known client events to reach addon handlers in order, in addition to all named checks. Existing check lists SHALL retain their behavior.

#### Scenario: Repeated delivery
- **WHEN** a scenario requires two bag updates and a single dispatch reaches two addon handlers
- **THEN** the report lists one matched update and one remaining update and verification fails

#### Scenario: Unrelated deliveries
- **WHEN** only test listeners receive an event, dispatch fails, or a load names another addon
- **THEN** that dispatch contributes no evidence

#### Scenario: Reload
- **WHEN** the target handles its load before and after reload with unrelated events between
- **THEN** both loads count in order across the reload
