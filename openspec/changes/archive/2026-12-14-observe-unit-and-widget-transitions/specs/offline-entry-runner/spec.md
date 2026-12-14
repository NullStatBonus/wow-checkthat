## ADDED Requirements
### Requirement: Retain model pose and child bounds
Level 9 SHALL keep frozen animation and kit state per model and size supported frames from child bounds.

#### Scenario: Change animation playback
- **WHEN** playback replaces a frozen pose and a kit is stopped
- **THEN** the new animation remains and other models keep their kits

#### Scenario: Resize a Forever frame
- **WHEN** a frame resizes to the bounds of its visible children
- **THEN** the new size uses local frame units and respects protected frame restrictions
