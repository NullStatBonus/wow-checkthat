## ADDED Requirements
### Requirement: Quest metadata and player state queries
Level 9 SHALL read watch, quest metadata, movement and player availability queries from the corresponding fixture records.

#### Scenario: Distinguish quest references
- **WHEN** the log contains collapsed headers
- **THEN** Era hard watches follow visible positions and Forever story queries use quest IDs

#### Scenario: Check independent login state
- **WHEN** a login fixture has a temporary network disconnect
- **THEN** the login query remains independent of the connection query
