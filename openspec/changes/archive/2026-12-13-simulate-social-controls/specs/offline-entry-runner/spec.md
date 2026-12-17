## ADDED Requirements

### Requirement: Social panel state and controls

At level 9 the runner SHALL reflect supported social state in panel visibility, selection and status events. Forever controls SHALL remain scoped to the client inventory that defines them.

#### Scenario: Availability changes while the social panel is open

- **WHEN** a Forever character snapshot changes effective Quick Join availability after initialization with queue support
- **THEN** the open panel updates its tabs, removes unavailable content and preserves other available options

#### Scenario: Social system becomes unavailable

- **WHEN** the social UI flag changes from enabled to disabled
- **THEN** the runner delivers a single status event with the new state and the active panel closes

#### Scenario: Invalid social settings

- **WHEN** a Forever fixture supplies a non-boolean value for a social system or Quick Join flag
- **THEN** the runner rejects that snapshot and retains the previous state

#### Scenario: Shared panel and block actions

- **WHEN** an addon toggles a registered panel or selects a blocked account by index
- **THEN** both client simulations expose the current panel registration and an independent block selection
