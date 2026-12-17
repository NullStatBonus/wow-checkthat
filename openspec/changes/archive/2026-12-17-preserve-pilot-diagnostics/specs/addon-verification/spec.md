## ADDED Requirements

### Requirement: Diagnose the same assumption across pilot faults

RowCheck SHALL allow diagnostic review when all expected faults fail at the intended checks and only assumptions from the clean scenario remain. Verification SHALL still fail.

#### Scenario: Same assumed event in the clean and broken workflows
- **WHEN** both workflows use the same default for a predicted card
- **THEN** the diagnostic guide identifies the default and the fault earns no detection credit

#### Scenario: Additional limitation
- **WHEN** a mutant relies on an additional default or survives the test
- **THEN** the diagnostic guide stays blocked
