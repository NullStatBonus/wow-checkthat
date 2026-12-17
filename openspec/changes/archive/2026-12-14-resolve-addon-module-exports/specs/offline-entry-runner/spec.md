## ADDED Requirements

### Requirement: Isolated Forever module exports
At level 9 a Forever addon Lua file SHALL resolve relative imports from successful earlier Lua returns within the current TOC load only.

#### Scenario: Nested addon load
- **WHEN** a consumer loads another addon before repeating a relative import
- **THEN** its original module retains its identity and no export from the nested load leaks into its lookup

#### Scenario: Invalid or premature import
- **WHEN** a file requests an unknown, later or traversal path
- **THEN** no value is resolved and no filesystem lookup occurs

### Requirement: Fixture-only debug requests and legacy reads
Level 9 SHALL record eligible map and kiosk request arguments without changing the simulated location or starting a session and SHALL expose explicit legacy talent data.

#### Scenario: A debug object is ambiguous
- **WHEN** two fixture maps contain the requested object index
- **THEN** the previous valid request is unchanged

#### Scenario: Kiosk start with an enabled session fixture
- **WHEN** the addon supplies no arguments on Era or a valid duration on Forever
- **THEN** the session fixture records only the request

#### Scenario: Era point budget
- **WHEN** a talent fixture supplies a budget and an unspent count
- **THEN** the two queries read their respective values independently
