## ADDED Requirements

### Requirement: Frozen plain table additions
Level 9 SHALL reject an ordinary write to an absent key of a frozen table that originally had no metatable. It SHALL preserve the original object, its public metatable result and raw reads.

#### Scenario: Short-lived addition
- **WHEN** addon code attempts to add a new key and then remove it before a state check
- **THEN** the first write raises and the key remains absent

#### Scenario: Harness restoration
- **WHEN** test code retains the original plain table after the simulated client is removed
- **THEN** the temporary guard no longer affects the table
