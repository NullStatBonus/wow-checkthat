## ADDED Requirements

### Requirement: Report incomplete recorded item results

Level 9 SHALL limit confidence to PARTIAL or lower when an addon receives a missing value in a recorded non-nil item return position. The item harvest SHALL retain available static minimum level, stack limit, sell price, expansion ID, set ID, reagent flag and description from the existing call as optional fields.

#### Scenario: Unrecorded description

- **WHEN** an addon queries an item with 18 recorded results, only position 16 marked nil and no description available for replay
- **THEN** the report identifies the item API as a chosen default

#### Scenario: Complete record with empty values

- **WHEN** the item result contains every recorded non-nil position including zero, false and empty text
- **THEN** the item result does not reduce confidence
