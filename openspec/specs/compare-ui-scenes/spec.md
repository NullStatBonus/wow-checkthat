# compare-ui-scenes Specification

## Purpose

Compare captured screens and control state with approved local references.

## Requirements

### Requirement: Compare captured UI scenes

The toolkit SHALL support this workflow only on request. Report layout errors, missing references, image differences and incomplete artwork separately. Never update references during a test.

#### Scenario: Compare captured UI scenes

- **WHEN** an approved scene moves a button
- **THEN** comparison reports the change and preserves the approved baseline

#### Scenario: Ordinary runs

- **WHEN** a test runs without visual options
- **THEN** no browser, asset resolution or capture is required
