## ADDED Requirements

### Requirement: Check saved assertion identity

Strict drift and failed fact extraction SHALL reject a required outcome whose recorded kind, source, label or scope conflicts with its assertion. Missing identity fields SHALL retain positional attribution.

#### Scenario: Different scopes
- **WHEN** a run-wide check has a failed outcome marked with attempt scope
- **THEN** the outcome cannot confirm a predicted failure or provide a regression fixture

#### Scenario: Passing outcome without details
- **WHEN** a passing outcome omits identity fields
- **THEN** the existing checks for plan, position, result and run provenance still apply
