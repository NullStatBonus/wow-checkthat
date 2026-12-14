## ADDED Requirements

### Requirement: Virtual vehicle seats

The level 9 runner SHALL use explicit vehicle seat records and optional indicator positions for seat queries and simulated passenger changes.

#### Scenario: A passenger changes seats

- **WHEN** the current seat allows switching and the player moves to an available permitted seat
- **THEN** the new occupancy is visible to passenger change listeners
- **AND** an occupied or blocked destination leaves the seating unchanged

#### Scenario: An indicator uses a different display order

- **WHEN** an indicator position references the second seat
- **THEN** it resolves to that virtual index and the provided normalized coordinates

#### Scenario: Invalid indicator data

- **WHEN** an indicator references a missing seat
- **THEN** validation fails before replacing the player state
