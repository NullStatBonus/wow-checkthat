## ADDED Requirements

### Requirement: Forever locale and interaction queries

The level 9 Forever harness SHALL answer supported locale operations and custom aura and click queries from the selected state.

#### Scenario: Independent locale contexts

- **WHEN** a test changes a context locale
- **THEN** number and plural operations in that context use its rules without changing the active locale

#### Scenario: Parse a localized value

- **WHEN** a numeric string has invalid grouping or trailing input
- **THEN** the parser does not accept a partial value

#### Scenario: Read custom aura options

- **WHEN** a caller supplies ordinary application, dispel, duration bar or caster options
- **THEN** the result retains supported selections and applies documented defaults

#### Scenario: Resolve click interactions

- **WHEN** a binding maps a modified button to targeting or the context menu
- **THEN** the interaction query resolves the default button from the current profile

#### Scenario: Use compatibility methods

- **WHEN** the stock compatibility file provides click modifier wrappers and their slots have no provider
- **THEN** the wrappers call the current global functions without replacing unrelated namespace methods
