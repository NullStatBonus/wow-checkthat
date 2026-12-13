## Purpose
Run independent checks efficiently without omitting their inputs or weakening release gates.

## ADDED Requirements

### Requirement: Preserve isolated tests
The runner SHALL distribute explicitly independent methods across workers and preserve whole-class execution by default.

#### Scenario: Selected class
- **WHEN** a caller selects a class marked independent
- **THEN** each test in the class runs exactly once

### Requirement: Honor optional source tests
The Lua runner SHALL preserve client source paths only for explicitly enabled source tests.

#### Scenario: Default execution
- **WHEN** the opt-in is absent
- **THEN** child tests cannot read either configured source path from the environment

### Requirement: Validate version increases
Release checks SHALL reject malformed increases and schema exemptions without a real major increase.

#### Scenario: False major increase
- **WHEN** the facts mark a minor release as a major increase with a breaking schema change
- **THEN** the gate blocks the change
