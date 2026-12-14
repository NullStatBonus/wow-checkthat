## ADDED Requirements
### Requirement: Observe layout and item feedback
The listener SHALL exercise layout, gamepad and socket callbacks through modeled actions.

#### Scenario: Activate a saved layout
- **WHEN** a local layout is saved and another is selected
- **THEN** each queued callback carries its own layout snapshot and a false reconciliation flag

#### Scenario: Commit a gem
- **WHEN** a gem is previewed, accepted and the socket window closed
- **THEN** the listener observes the cursor release, socket updates, success and close
