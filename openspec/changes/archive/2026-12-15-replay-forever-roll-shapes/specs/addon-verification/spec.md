## ADDED Requirements

### Requirement: Replay captured roll shapes and report reader failures
Forever chat calibration SHALL replay both observed roll prefix lengths through RandomRoll and compare the complete anonymized structure.

#### Scenario: Roll with three words before the result
- **WHEN** the observed shape contains three words before the roll result
- **THEN** replay uses a synthetic two-word player name and rejects a changed range separator

#### Scenario: Focused chat reader raises an error
- **WHEN** a public chat reader raises an error on a pending type in play mode
- **THEN** CTProbe reports the first miss without error text or credit and keeps listening
