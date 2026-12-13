## ADDED Requirements

### Requirement: Build-matched UI source bootstrap

The maintainer setup SHALL verify both pinned UI commits against the matching client builds, exercise native callbacks and keep source files local.

#### Scenario: Existing checkout differs

- **WHEN** a configured bootstrap checkout has changes or a different commit
- **THEN** setup stops without replacing that checkout

#### Scenario: Duplicate model

- **WHEN** the baseline comparison finds a new standalone model for an entry already supplied by the matching UI source
- **THEN** it names the entry and fails the comparison

#### Scenario: Shared help controls

- **WHEN** the matching UI source supplies the help tooltip mixin and external link dialog
- **THEN** level 9 binds the shared tooltip lifecycle and dispatches the original popup callbacks
