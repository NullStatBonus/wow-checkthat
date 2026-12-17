## ADDED Requirements

### Requirement: Recorded times bound each card's attempts

Strict drift, addon verification and failed fact replay SHALL require recorded times to be numeric and nondecreasing from run start through each attempt start and finish on the same card to run end. Missing times SHALL remain optional.

#### Scenario: A card finished after the run ended

- **WHEN** an attempt records a finish later than the run end
- **THEN** it cannot supply verification credit or a failed fact fixture

#### Scenario: Concurrent background work

- **WHEN** two attempts on one card share a boundary time and a later card finishes first
- **THEN** neither equality nor the other card's completion order invalidates the history
