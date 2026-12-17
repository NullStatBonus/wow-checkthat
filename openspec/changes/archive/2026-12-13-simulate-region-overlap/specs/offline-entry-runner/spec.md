## ADDED Requirements

### Requirement: Observable widget interactions

At level 9 the runner SHALL evaluate overlap in screen space and preserve the supported client's region state and input callbacks.

#### Scenario: Overlapping scaled regions
- **WHEN** anchored regions with different effective scales overlap
- **THEN** intersection is true in either order and becomes false when separated

#### Scenario: Independent layout flags
- **WHEN** an addon changes one region's layout collapse flag
- **THEN** only that region reflects the change and protected frames keep their value in combat

#### Scenario: Delegated drag
- **WHEN** a visible source transfers capture and then hides during drag start
- **THEN** the visible delegate receives the stop callback and hooks

#### Scenario: Aborted drag
- **WHEN** the owner aborts during drag start
- **THEN** the runner stops once and skips the movement delta

#### Scenario: Scripted focus
- **WHEN** a Forever region accepts scripted focus
- **THEN** enter and leave scripts receive the motion flag without moving keyboard focus
