## ADDED Requirements

### Requirement: Stock restricted execution checks for addon callers
Level 9 SHALL use the pinned restricted execution functions for ordinary addon calls when all three exports and the matching infrastructure are available.

#### Scenario: Direct closure call
- **WHEN** ordinary addon code supplies a writable restricted table and a closure body
- **THEN** the stock rejection reaches the caller without running the body or changing frame protection

#### Scenario: Isolated initialization
- **WHEN** the restricted execution module initializes
- **THEN** the host string metatable and its method lookup remain unchanged

#### Scenario: Incomplete module
- **WHEN** any of the three public exports is missing
- **THEN** the loader keeps all three fallback providers
