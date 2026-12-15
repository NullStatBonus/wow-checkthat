## ADDED Requirements

### Requirement: Pinned class identity and tutorial ownership
Level 9 SHALL use one class registry per simulated client when the pinned library is available and retain its packaged fallback otherwise.

#### Scenario: An addon derives from a tutorial
- **WHEN** a Forever addon constructs a subclass of the tutorial base
- **THEN** instance checks recognize both the base and the active Object class

### Requirement: Independent PvP failure records
Forever SHALL keep PvP talent failure IDs separate from ordinary talent failures.

#### Scenario: Clear PvP failures
- **WHEN** a hook clears its PvP failure list
- **THEN** ordinary talent failures remain available
