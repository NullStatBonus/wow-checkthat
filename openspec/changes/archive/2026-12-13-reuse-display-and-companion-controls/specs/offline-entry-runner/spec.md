## ADDED Requirements

### Requirement: Source-backed display controls

With matching local UI definitions, level 9 SHALL connect the named Forever mirror timer container and gamepad cursor to their scripts and template children.

#### Scenario: Timer capacity

- **WHEN** all three timer bars are in use
- **THEN** a fourth start is ignored and a new start can reuse a stopped bar

#### Scenario: Display change

- **WHEN** the active gamepad cursor receives a UI scale change
- **THEN** it recomputes its bounds and returns to their center
