## ADDED Requirements

### Requirement: Keep explicit Era dungeon selections separate from queues
Level 9 SHALL maintain distinct pending dungeon IDs in insertion order per supplied Era category without enabling finders or changing queue state.

#### Scenario: Clear one category
- **WHEN** the addon clears a category in an explicit Era selection map
- **THEN** other categories and checkbox preferences retain their values and no queue event fires

#### Scenario: Omit the selection map
- **WHEN** the addon attempts to select a dungeon without an Era selection map
- **THEN** the call remains unresolved
