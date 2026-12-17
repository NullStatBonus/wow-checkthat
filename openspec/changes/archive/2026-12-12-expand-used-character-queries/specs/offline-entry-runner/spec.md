## ADDED Requirements

### Requirement: Character queries follow the current selection

The level 9 simulator SHALL resolve supported profession, quest, inventory and social queries from the current fixture on clients that expose them.

#### Scenario: Recipe list changes

- **WHEN** a filter hides a selected recipe
- **THEN** visible row queries describe the filtered list and the old index cannot select another recipe

#### Scenario: Character data changes

- **WHEN** a character fixture replaces roster, bag or quest data
- **THEN** subsequent lookups use the replacement data
