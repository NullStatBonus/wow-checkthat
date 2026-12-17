## ADDED Requirements

### Requirement: Separate UI behavior from hook availability

The offline runner SHALL distinguish hook availability from behavior and report incomplete coverage without rounding to completion.

#### Scenario: Empty target

- **WHEN** a test hooks and calls an empty global
- **THEN** the hook fires and the call counts as defaulted
- **AND** an available UI implementation can replace the empty target without replacing stateful models

#### Scenario: UI effects

- **WHEN** fixtures supply cursor ownership, emotes, edit viewports, appearance data or managed and compact regions
- **THEN** the runner applies the supported client UI changes to those fixtures

#### Scenario: Comparable inventory

- **WHEN** an older checkout credits shared empty functions or generic widget actions as behavior
- **THEN** the comparison classifies those placeholders consistently across checkouts
- **AND** a remaining gap prevents a complete percentage
