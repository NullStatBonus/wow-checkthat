## ADDED Requirements

### Requirement: Era catalog detail opt-in
Level 9 SHALL reuse the existing dungeon detail queries on Era only when the fixture sets catalogDetails to true.

#### Scenario: Explicit catalog
- **WHEN** an Era test supplies a catalog with details enabled
- **THEN** reward links, cap tuples, encounter progress, configured best choice and ordered random pools use the supplied dungeon IDs without joining a queue

#### Scenario: Catalog details omitted
- **WHEN** the Era fixture omits or disables catalogDetails
- **THEN** the nine queries retain their unresolved results and call reporting
