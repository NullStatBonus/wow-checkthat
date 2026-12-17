## ADDED Requirements

### Requirement: Packaged high-use coverage guard
The packaged probe SHALL check headline names used by at least three addon families independently of configured UI trees.

#### Scenario: High-use default
- **WHEN** either packaged client supplies only a default or stub for a qualifying name
- **THEN** the guard fails and identifies the gap even if a local UI tree supplies an implementation
