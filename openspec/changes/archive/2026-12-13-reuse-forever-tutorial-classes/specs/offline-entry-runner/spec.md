## ADDED Requirements

### Requirement: Shared tutorial class identity

With matching Forever UI source, level 9 SHALL build missing tutorial watchers with the existing class factory and retain their exported names.

#### Scenario: Watcher registration

- **WHEN** the dragonriding tutorial registers with its completion flag clear
- **THEN** the watcher is an instance of the shared tutorial base and registration starts it
- **AND** registration with the flag set adds no watcher

#### Scenario: Exported class alias

- **WHEN** an addon creates an empowered spell watcher by the client global name
- **THEN** it receives the original ability watcher even though the constructor name differs
