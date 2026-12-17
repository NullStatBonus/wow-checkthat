## ADDED Requirements

### Requirement: Addon performance message fixtures
Level 9 SHALL accept a profiler message on the player and expose a copy through the engine query. With source enabled, the runner SHALL use the stock warning logic and callbacks.

#### Scenario: No warning
- **WHEN** no message is supplied or profiling is disabled
- **THEN** the query returns no values and the profiler schedules no new polling

#### Scenario: Repeated warning in combat
- **WHEN** a message remains pending during combat and the clock reaches the next poll outside combat
- **THEN** the client marks the affected addon and displays the message type once per session

#### Scenario: Warning confirmation
- **WHEN** a test accepts an addon-specific warning
- **THEN** the simulated client receives the named disable and reload requests

#### Scenario: Invalid message
- **WHEN** a message is missing a required field or has an invalid type or metric
- **THEN** the fixture rejects the update and preserves the previous player state
