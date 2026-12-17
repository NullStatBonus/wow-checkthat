## ADDED Requirements

### Requirement: Empty slot result counts

At level 9 the harness SHALL preserve the difference between no return values and a single nil for measured empty inventory slots.

#### Scenario: Empty player equipment
- **WHEN** an addon requests the link of an empty worn player slot
- **THEN** GetInventoryItemLink returns zero results

#### Scenario: Empty bag slot
- **WHEN** an addon requests the ID or item info of an empty bag slot through C_Container
- **THEN** each function returns zero results
- **AND** after placing an item there each function returns its populated answer
