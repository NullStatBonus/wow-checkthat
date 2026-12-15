## ADDED Requirements

### Requirement: Cache and character update notifications
Level 9 SHALL deliver tooltip completion, portrait, faction, battlefield, spell and group notifications from client state. Forever SHALL also deliver cursor, source collection and trait tree changes.

#### Scenario: Duplicate tooltip request
- **WHEN** an addon queries the same uncached item through a tooltip twice before delivery
- **THEN** one tooltip data update arrives when the item is readable

#### Scenario: Changed collection source
- **WHEN** a Forever transmog source becomes collected in the next source snapshot
- **THEN** the addon receives the changed source ID

#### Scenario: Incoming loot
- **WHEN** a Forever fixture supplies an encounter loot notice
- **THEN** the addon receives the notice without a synthetic change to inventory
