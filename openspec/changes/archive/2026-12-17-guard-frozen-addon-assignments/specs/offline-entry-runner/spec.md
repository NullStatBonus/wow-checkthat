## ADDED Requirements

### Requirement: Reject writes to existing frozen fields in addon Lua
Level 9 SHALL guard field and index assignment targets in addon Lua files of TOCs mentioning freeze. The guard SHALL retain table identity, preserve reads and defer the error until the write. It SHALL leave lower levels unchanged.

#### Scenario: Replace or delete a frozen entry
- **WHEN** a guarded assignment targets a previously frozen entry through a local alias or a nested field
- **THEN** the write raises without mutation and a protected caller can observe the error

#### Scenario: An addon delegates new fields
- **WHEN** a guarded write targets a missing field with an existing __newindex table
- **THEN** the assignment can reach the delegate without changing any frozen field

#### Scenario: The same source loads on another client
- **WHEN** the runner reuses compiled source on reload
- **THEN** guarded writes use the active client registry

#### Scenario: Report restriction limits
- **WHEN** an addon uses a partial freeze or secret key guard or calls the unsupported dynamic hook restriction
- **THEN** the test and verification tools warn about that limit for the affected client and keep confidence below HIGH
- **AND** the dynamic hook restriction remains a strict failure
