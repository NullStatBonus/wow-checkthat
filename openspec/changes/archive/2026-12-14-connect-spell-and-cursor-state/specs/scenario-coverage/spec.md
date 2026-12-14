## ADDED Requirements
### Requirement: Cast and grid observations
The listener SHALL record staged channel, reticle and drag callbacks from state and actions.

#### Scenario: Adjust a staged channel
- **WHEN** a channel with explicit stages and stable identity changes duration
- **THEN** the listener receives an empower update distinct from an ordinary channel update

#### Scenario: Swap two action slots
- **WHEN** an action replaces a held action on the cursor
- **THEN** the grid stays visible until the cursor clears
