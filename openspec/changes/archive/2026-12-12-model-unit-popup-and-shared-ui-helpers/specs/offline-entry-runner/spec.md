## ADDED Requirements

### Requirement: Level 9 unit menu inheritance
The packaged runner SHALL preserve client-specific menu order and distinguish inherited getters from button overrides.

#### Scenario: Enumerate unit menu entries
- **WHEN** an addon assembles a menu containing inline groups
- **THEN** it receives the children of those groups in order with ordinary buttons intact

#### Scenario: Dynamic button availability
- **WHEN** a button overrides the base availability check and the override has no model
- **THEN** the runner does not install the unconditional base answer for that check

### Requirement: Level 9 shared UI helpers
The runner SHALL expose floating chat state and supported client formatting, tooltip, dropdown and scrolling behavior at level 9.

#### Scenario: Persist a chat window
- **WHEN** dragging stops and the window saves its geometry
- **THEN** its stored position and dimensions reflect the updated frame

#### Scenario: Tooltip wrapping
- **WHEN** the addon explicitly disables wrapping for a colored double line
- **THEN** the tooltip receives that false value and the supplied offset
