## ADDED Requirements

### Requirement: Detect stale report timers and lost disabled settings
Paired controls SHALL detect both a stale callback clearing a replacement run's queued report and a saved false setting reverting to true on reload on both clients.

#### Scenario: An old timer fires with another report pending
- **WHEN** the new run receives another bag event before its own timer fires
- **THEN** the clean case delivers one report and the faulty case fails the report count check

#### Scenario: A player disables a default setting
- **WHEN** the addon reloads after a click saves false
- **THEN** the clean case retains false and the faulty case fails the saved setting check
