## ADDED Requirements

### Requirement: Level 9 alert queues and client callbacks

The runner SHALL respect client alert readiness and queue limits and preserve evidence of unresolved display callbacks.

#### Scenario: Forever waits for its first frame

- **WHEN** variables and the world have loaded but the first frame has not rendered
- **THEN** queued alerts wait for the first rendered frame and its deferred update

#### Scenario: Missing alert setup

- **WHEN** an alert reaches display with an unresolved setup callback
- **THEN** the runner records the missing call at display time

#### Scenario: Timed camping dialog

- **WHEN** a camping dialog opens without a time argument
- **THEN** its initial label is blank and the first timer update supplies the duration

### Requirement: Isolated source callback loading

The runner SHALL retain working base implementations when a selected client override fails to load.

#### Scenario: Failed game event override

- **WHEN** an override changes a shared handler and raises an error during loading
- **THEN** the shared implementation remains available without partial changes

#### Scenario: Static chat configuration

- **WHEN** a matching static source row changes a chat subscription
- **THEN** the selected window reflects the change and unmatched dynamic callbacks remain unresolved
