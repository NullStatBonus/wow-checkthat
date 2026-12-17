## ADDED Requirements

### Requirement: Forever routing and known event names

The offline runner SHALL accept the event names registered through Forever's active routing tables without inferring an undocumented payload. Level 9 SHALL start the corresponding client dispatch only on explicit registration.

#### Scenario: Shared event registration

- **WHEN** a fixture initializes Forever events and replaces the trial-cap handler
- **THEN** the trial level event reaches the replacement with the original event name and payload

#### Scenario: Inactive track

- **WHEN** a handler occurs only in another track's routing table
- **THEN** the Forever routing scan does not add it

### Requirement: Shared level 9 controls

The simulator SHALL retain control state across list updates, unit changes and cooldown adjustments. It SHALL model custom camera selection independently for each model.

#### Scenario: Pause a percentage display

- **WHEN** an addon selects a percentage outside the unit interval
- **THEN** the displayed percentage clamps to the nearest bound and the cooldown remains paused

#### Scenario: Rebind a compact unit frame

- **WHEN** a compact frame changes units
- **THEN** subscriptions and display flags follow the new unit

#### Scenario: Scroll list position

- **WHEN** an addon advances the fixture clock through a list interpolation
- **THEN** the list settles at the requested bounded offset
