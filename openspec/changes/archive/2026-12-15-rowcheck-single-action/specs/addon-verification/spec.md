## ADDED Requirements

### Requirement: Unambiguous RowCheck selection

RowCheck SHALL hide its manual position action during the bundled automatic plan and retain it for older manual plans.

#### Scenario: A saved selection exists

- **WHEN** the bundled RowCheck run starts
- **THEN** only the selection button is available before reload
- **AND** a premature position report cannot satisfy the reload check
