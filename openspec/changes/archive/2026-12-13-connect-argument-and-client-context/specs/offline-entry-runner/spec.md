## ADDED Requirements

### Requirement: Argument and client context preservation

Level 9 SHALL preserve argument positions, frame source context and current client settings in supported queries.

#### Scenario: Argument transformation
- **WHEN** a callback maps arguments with nil holes
- **THEN** each argument produces one return slot and a secret remains inaccessible to addon code

#### Scenario: Copied table graph
- **WHEN** Forever copies a table with repeated references and a cycle
- **THEN** the copy contains the same reference relationships without sharing the original tables

#### Scenario: Frame factory
- **WHEN** the caller excludes a helper file from source locations
- **THEN** direct and widget source queries identify its caller

#### Scenario: Active locale and level caps
- **WHEN** the active locale and level caps are configured independently of pending settings
- **THEN** queries use the active locale and configured caps

#### Scenario: Friendly history
- **WHEN** the player selects an enemy after a friendly unit and requests the last friend
- **THEN** the last friendly unit becomes the target
