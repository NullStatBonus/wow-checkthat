## ADDED Requirements

### Requirement: Map and panel controls preserve interaction state

Level 9 SHALL preserve supported panel input, world map transitions and Forever pin and visual alert state when local UI source is absent.

#### Scenario: Resize without user input

- **WHEN** the target changes size without an active resize handle
- **THEN** the original size handler runs on both clients and only Era enforces the handle bounds

#### Scenario: Finalize an edited slider value

- **WHEN** a player finalizes a value above the slider maximum
- **THEN** the slider receives the maximum and the user input flag

#### Scenario: Configure map dimensions

- **WHEN** the map initializes its maximize and minimize buttons
- **THEN** it uses the corresponding client dimensions and connects both callbacks

#### Scenario: Display a Forever toast

- **WHEN** a toast is already displaying and a new display event arrives
- **THEN** the active toast prevents a second immediate display
