## ADDED Requirements

### Requirement: Check release card evidence before replay

Addon verification SHALL identify every expanded step without a required assertion before running replay or issuing a player handoff.

#### Scenario: Visual check has only diagnostics
- **WHEN** a visual check has a player verdict and only diagnostic assertions
- **THEN** verification names the step before replay and ordinary plan validation still accepts the card
