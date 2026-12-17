## ADDED Requirements

### Requirement: Consistent spell identifiers
Level 9 SHALL resolve the same player spell by its ID, unique name and generated spell link for metadata, flag, cooldown and power cost queries.

#### Scenario: Fixture changes
- **WHEN** a character spellbook replaces a harvested spell's name and icon
- **THEN** the new link resolves to the configured spell and removing the book restores the harvested metadata

#### Scenario: Empty power cost
- **WHEN** a fixture supplies an empty list of costs for a spell with a recorded cost
- **THEN** a power cost query returns the empty list for each identifier
