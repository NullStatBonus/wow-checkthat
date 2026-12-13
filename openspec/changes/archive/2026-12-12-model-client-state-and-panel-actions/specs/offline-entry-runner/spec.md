## ADDED Requirements

### Requirement: Offline client records and panel state

Level 9 SHALL resolve supported client, progression, storage and panel queries from current simulated state.

#### Scenario: Unit disappears

- **WHEN** the only visible unit with a given creature family is removed
- **THEN** the family disappears from the simulated catalog unless a fixture also defines it

#### Scenario: Repeated storage sort

- **WHEN** an addon repeats the same sort without intervening changes
- **THEN** items remain in stable positions without loss or duplication

#### Scenario: Inspect a client record

- **WHEN** an addon modifies a returned expansion display record
- **THEN** later lookups retain the original fixture data
