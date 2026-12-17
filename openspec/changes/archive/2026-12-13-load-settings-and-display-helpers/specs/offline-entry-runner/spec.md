## ADDED Requirements

### Requirement: Template size inheritance and isolated settings definitions

Level 9 SHALL apply template dimensions to Lua-created frames before load scripts and keep failed client settings patches out of the live fixture.

#### Scenario: Inherited dimensions

- **WHEN** a derived template specifies only height and its base specifies both dimensions
- **THEN** a frame created in Lua uses the base width and derived height
- **AND** level 8 preserves its previous behavior

#### Scenario: Incomplete settings checkout

- **WHEN** a client settings patch lacks its base or fails after modifying a method
- **THEN** it changes neither the census fallback nor the last successful source definition

#### Scenario: Notification reuse

- **WHEN** a released large notification is acquired under another parent
- **THEN** it keeps the large template dimensions and uses only the new anchor
