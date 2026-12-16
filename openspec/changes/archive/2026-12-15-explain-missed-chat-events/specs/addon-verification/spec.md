## ADDED Requirements

### Requirement: Explain missed public chat observations
CTProbe SHALL distinguish focused watch and play in its session log. It SHALL report the first missed event per pending public chat type during play without message text or sender identifiers.

#### Scenario: The event body is unavailable
- **WHEN** a public chat event carries unreadable text during play
- **THEN** the probe reports the event type and reason while keeping the scene pending

#### Scenario: A later event succeeds
- **WHEN** an unambiguous match arrives after a warning
- **THEN** the probe records its structure and confirms success
