## ADDED Requirements

### Requirement: Detect incomplete collection scans
The seeded gate SHALL require both clients to detect truncated bag scans and aura walks through named addon label checks.

#### Scenario: Empty slot before the final stack
- **WHEN** stacks of two and five matching items occupy slots one and four with slot two empty
- **THEN** stopping at the empty slot shows two instead of seven
- **AND** the clean label clears to zero on the next simulated bag update

#### Scenario: Buff on a later page
- **WHEN** the requested buff appears on the second filtered page
- **THEN** reading only the first page fails the buff name check
- **AND** the clean label clears when a second simulated aura update removes the buff
