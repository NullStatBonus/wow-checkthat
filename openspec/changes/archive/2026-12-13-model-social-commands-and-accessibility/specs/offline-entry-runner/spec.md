## ADDED Requirements

### Requirement: Social commands and stock controls preserve client state

The level 9 harness SHALL route supported direct social command callbacks and update stock settings and indicator state on Classic Era and Forever.

#### Scenario: Open Who before opening group finder

- **WHEN** a direct Who callback receives an empty query and the client permits lookup
- **THEN** it selects the client-specific tab and sends the zone query within player level bounds

#### Scenario: Block an invalid channel operation

- **WHEN** the supplied player name exceeds the client byte limit
- **THEN** the command reports a usage error without invoking the channel operation

#### Scenario: Change a setting

- **WHEN** a registered language, accessibility or subtitle setting changes
- **THEN** the affected notice or preview reflects the current value

#### Scenario: Leave durability edit mode

- **WHEN** the preview ends
- **THEN** ordinary damage state controls visibility again
