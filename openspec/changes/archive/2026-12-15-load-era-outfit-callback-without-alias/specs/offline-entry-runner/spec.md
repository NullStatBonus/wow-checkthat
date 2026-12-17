## ADDED Requirements

### Requirement: Load the direct Era outfit callback
With pinned Era UI source level 9 SHALL expose the registered stock outfit callback without synthesizing a slash alias.

#### Scenario: Toggle an outfit by player index
- **WHEN** an addon invokes the callback with a forced outfit index and then repeats the index without the prefix
- **THEN** the matching fixture outfit is selected and the equipped outfit is restored
- **AND** the slash command hash has no synthetic outfit entry
