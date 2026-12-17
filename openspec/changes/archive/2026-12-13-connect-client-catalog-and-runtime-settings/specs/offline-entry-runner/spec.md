## ADDED Requirements

### Requirement: Client catalog and runtime queries

Level 9 SHALL use the selected client catalog and current session state for template, widget and runtime queries.

#### Scenario: Addon XML registration
- **WHEN** an addon defines a virtual template
- **THEN** the template list includes it once and caller edits cannot mutate the census

#### Scenario: Named frame alias
- **WHEN** a global references a frame with a different name
- **THEN** a first click lookup does not cache the alias

#### Scenario: Display profile
- **WHEN** the selected monitor has different windowed and fullscreen dimensions
- **THEN** resolution selection uses the current mode and scaled dimensions follow the render scale

#### Scenario: Console text
- **WHEN** a caller echoes text that resembles a command
- **THEN** the console emits text without executing it

#### Scenario: Temporary pet
- **WHEN** the clock passes a configured pet deadline
- **THEN** remaining time stays at zero until dismissal clears the timer
