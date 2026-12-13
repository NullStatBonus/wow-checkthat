## Purpose
Show which expected addon outcomes ran on each supported client.

## ADDED Requirements

### Requirement: Gate on observed outcomes
When a scenario manifest is supplied, ct test SHALL require exactly one passing test per declared client and scenario with every listed assertion label observed.

#### Scenario: No assertion
- **WHEN** a passing scenario runs no checks
- **THEN** coverage fails even if simulation confidence is HIGH

#### Scenario: Filtered run
- **WHEN** a filter omits a required client or scenario
- **THEN** the omitted requirement remains unresolved

#### Scenario: Pure logic
- **WHEN** a passing test verifies all required outcomes without UI interaction
- **THEN** the scenario counts as verified

### Requirement: Consistent CI result
Text, JSON and JUnit SHALL fail when any requested gate fails.

#### Scenario: Confidence threshold
- **WHEN** a passing test falls below the requested confidence
- **THEN** JUnit reports failure and the process exits with status 1
