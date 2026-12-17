## ADDED Requirements

### Requirement: Quest selection and map tracking use current fixture state

The runner SHALL resolve quest text, timers and objectives against the selected quest and expose client-specific map filter and pin updates without adding guessed reads during initialization.

#### Scenario: Select by quest ID

- **WHEN** a Forever addon selects a timed quest after the first log row by ID
- **THEN** its timer and objectives belong to that quest

#### Scenario: Hide a tracking pin

- **WHEN** a visible Forever tracking pin subscribes to target changes and then hides
- **THEN** it responds while visible and stops receiving updates after it hides

#### Scenario: Request quest lines

- **WHEN** a Forever fixture supplies quest lines for a map and the addon requests an update
- **THEN** the runner delivers a deferred update and exposes the matching records

#### Scenario: Open a quest panel

- **WHEN** a quest event opens a different panel on either client
- **THEN** the runner hides the previous panel and updates the active panel
