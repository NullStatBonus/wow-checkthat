## ADDED Requirements

### Requirement: Fresh widget getter outcomes
Full historical W23 replay SHALL compare recorded boolean results, raised errors and window references on each client without requiring full captures from focused collection.

#### Scenario: Fresh frame
- **WHEN** an addon calls GetWindow on a fresh frame without a window
- **THEN** it receives a single nil value

#### Scenario: Missing required index
- **WHEN** an addon requests a mask texture without an index
- **THEN** the level 9 client raises an error
