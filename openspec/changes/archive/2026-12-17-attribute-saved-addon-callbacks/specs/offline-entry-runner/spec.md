## ADDED Requirements

### Requirement: Preserve evidence through saved addon functions
Level 9 SHALL count calls through a named local or captured addon function when LuaJIT retains the binding but removes the addon frame.

#### Scenario: Local alias returns an unsupported API answer
- **WHEN** a test calls an addon helper through a local variable and the helper directly returns an unmodeled query
- **THEN** the query limits confidence on the affected client

#### Scenario: Captured addon function calls a measured helper
- **WHEN** a test callback invokes a captured addon function returning a measured helper answer
- **THEN** its underlying measurement is attributed once

#### Scenario: A test shadows an addon alias
- **WHEN** an inner local with the same name holds a game API directly
- **THEN** the test call does not count as addon evidence
