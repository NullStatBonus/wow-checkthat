## ADDED Requirements
### Requirement: Verify storage callbacks
Level 9 candidate verification SHALL compare bank snapshots and complete bag movement traces with the client observations.
#### Scenario: Queued move
- **WHEN** an addon picks up an item and moves it before queued events reach the addon
- **THEN** GetCursorInfo inside the pickup callback still identifies the picked item
#### Scenario: Return to source on Forever
- **WHEN** the picked item returns to its own slot
- **THEN** GetCursorInfo identifies the item during the unlock callback and reports an empty cursor during the following cursor change
#### Scenario: Partial trace
- **WHEN** only default cursor changes or incomplete pickups remain
- **THEN** the trace cannot establish bag transfer calibration
