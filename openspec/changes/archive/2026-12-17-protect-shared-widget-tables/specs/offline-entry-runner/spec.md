## ADDED Requirements

### Requirement: Protect shared widget tables from addon freeze calls
Level 9 SHALL reject freezing preexisting client frames and shared widget metatables and method tables by identity.

#### Scenario: An addon creates the first widget of a type
- **WHEN** the addon attempts to freeze the resulting shared metatable or method table
- **THEN** the operation fails and the shared table stays unfrozen

#### Scenario: An addon copies methods
- **WHEN** the addon copies methods into a new local table
- **THEN** the addon can freeze its own copy
