## ADDED Requirements

### Requirement: Initialize panel controls at level 9
The level 9 simulator SHALL initialize disabled panel button textures and the panel scrollbar state on both supported clients.

#### Scenario: Disabled panel button
- **WHEN** the loader runs on a disabled button
- **THEN** the three panel textures show the disabled state

#### Scenario: Panel scroll frame
- **WHEN** the scroll frame template loads
- **THEN** the slider bounds, value and offset start at zero and both arrows are disabled

#### Scenario: Named scrollbar
- **WHEN** only the named scrollbar is available and the frame requests a hideable bar and no thumb
- **THEN** the bar, arrows and thumb are hidden
