## ADDED Requirements

### Requirement: Preserve stock debug guards without executing commands
With pinned source level 9 SHALL use the stock script and table inspection guards and SHALL keep command text inert.

#### Scenario: Script permissions denied
- **WHEN** a debug command requires the dangerous script warning
- **THEN** the stock command requests the warning and no request is recorded

#### Scenario: Inspect data by path
- **WHEN** an allowed table inspection names a table through raw identifier keys
- **THEN** the character snapshot records the path without retaining or displaying the table

#### Scenario: Reject expressions
- **WHEN** the inspector receives a function call or a key available only through a metatable
- **THEN** the request stays unresolved and the function and metamethod never run
