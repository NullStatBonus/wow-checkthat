## ADDED Requirements

### Requirement: Shared controls use fixture state

Level 9 SHALL use client settings, time and unit context for supported alert, clock, chat and popup controls on Classic Era and Forever.

#### Scenario: Read alert options

- **WHEN** the client stores a zero-based alert option
- **THEN** the matching one-based dropdown row is selected

#### Scenario: Reset private aura settings

- **WHEN** a settings override is reset
- **THEN** the container returns its default value

#### Scenario: Inspect a unit

- **WHEN** a unit popup evaluates inspection
- **THEN** the unit context determines whether inspection is available

#### Scenario: Refresh a Forever bag

- **WHEN** a bag refreshes after a search
- **THEN** its item buttons reflect the current slot range and search results
