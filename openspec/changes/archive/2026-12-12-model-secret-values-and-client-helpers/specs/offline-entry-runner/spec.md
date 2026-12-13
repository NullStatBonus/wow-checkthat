## ADDED Requirements

### Requirement: Offline restrictions and client helper state

Level 9 SHALL preserve the observable state of supported restriction, widget, text and gameplay calls across repeated operations.

#### Scenario: Scrub wrapped values

- **WHEN** the caller scrubs a mixture of secret and public values
- **THEN** secret arguments become nil without losing trailing positions or public false values

#### Scenario: Set a forbidden aspect more than once

- **WHEN** a frame receives the same aspect repeatedly
- **THEN** its forbidden mask remains unchanged after the first addition

#### Scenario: Reset abbreviated number format

- **WHEN** an addon clears the formatter and then resets its breakpoints
- **THEN** the default rules return without changing an earlier copy
