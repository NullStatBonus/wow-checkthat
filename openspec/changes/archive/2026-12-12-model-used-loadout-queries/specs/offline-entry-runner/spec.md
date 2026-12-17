## ADDED Requirements

### Requirement: Current equipment and match queries

The level 9 simulator SHALL answer supported equipment, item, action bar and match queries from the configured state for each available API.

#### Scenario: Two saved slots require the same item

- **WHEN** the only matching item is in a bag
- **THEN** the set reports one item in inventory and one missing, with one corresponding bag location

#### Scenario: A save ignores an equipped slot

- **WHEN** a slot is ignored for a save and the pending mask is later cleared
- **THEN** the saved set still ignores that slot
