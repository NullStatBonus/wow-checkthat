## ADDED Requirements

### Requirement: Level 9 unit control state
The runner SHALL share current unit, selection and control state across modeled menu actions and callbacks.

#### Scenario: Unit selection changes
- **WHEN** an addon selects a role or toggles a raid marker
- **THEN** subsequent roster and marker queries reflect the change

#### Scenario: Clear a frame attribute
- **WHEN** a level 9 handler clears its own dispatch key
- **THEN** the key is removed without recursive dispatch and the call reports whether the key existed

#### Scenario: Existing Forever ping icon
- **WHEN** the current unit receives or loses a ping
- **THEN** its existing icon updates while direct template creation stays forbidden

#### Scenario: Change content pages
- **WHEN** a grid changes page
- **THEN** it updates the visible entries and reuses frames

#### Scenario: Cancel a held gamepad binding
- **WHEN** a Forever binding is superseded while held
- **THEN** its pending action is canceled
