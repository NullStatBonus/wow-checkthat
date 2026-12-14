## ADDED Requirements

### Requirement: Equipment and ability progress
The event probe SHALL observe item level, instance size and flyout knowledge changes through addon listeners.

#### Scenario: Learn a flyout spell
- **WHEN** a known fixture slot changes from unlearned to learned
- **THEN** the callback identifies the flyout and spell and reports true

#### Scenario: Remove equipment
- **WHEN** a cursor operation reduces average item level
- **THEN** the listener receives the average item level update
