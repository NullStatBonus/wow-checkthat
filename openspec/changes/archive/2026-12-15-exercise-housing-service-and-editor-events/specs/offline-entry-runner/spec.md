## ADDED Requirements

### Requirement: Explicit housing fixture observations
Level 9 SHALL keep housing disabled by default and report changes to supplied service state and stored decoration variants.

#### Scenario: Catalog refresh
- **WHEN** an enabled fixture supplies a new category and subcategory after an empty catalog
- **THEN** listeners receive the corresponding IDs and an unchanged snapshot does not repeat them

#### Scenario: Destroy a stored decoration
- **WHEN** a valid stored variant is destroyed
- **THEN** the listener can query its updated count using the compound key in the callback

#### Scenario: Blueprint response coverage
- **WHEN** the inventory exercises the local blueprint API on Forever
- **THEN** it distinguishes successful and failed responses without crediting Era with those callbacks
