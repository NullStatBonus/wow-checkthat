## ADDED Requirements

### Requirement: Level 9 tooltip and menu control delivery

Level 9 SHALL keep structured Forever tooltip data consistent with rendered line state and reset supported pooled controls before reuse on both clients.

#### Scenario: A matching tooltip instance changes

- **WHEN** a displayed Forever tooltip receives an update for its primary or appended instance
- **THEN** the next refresh queries live getters again and retains the original ordering

#### Scenario: A line is consumed

- **WHEN** a registered pre-call consumes a tooltip line
- **THEN** the line is absent and its post-calls do not run

#### Scenario: A tooltip request is denied

- **WHEN** the simulated frame access check denies a delegated setter
- **THEN** the getter does not replace the displayed data

#### Scenario: A menu region is recycled

- **WHEN** an attachment is released and reacquired
- **THEN** it does not retain the former attachment's scripts or anchors

#### Scenario: A help tip is dismissed

- **WHEN** a watched help tip is forcibly hidden
- **THEN** its old target cannot reactivate the released tip

#### Scenario: An overlay is stopped

- **WHEN** the owning frame disables an active glow
- **THEN** its effect is released for reuse
