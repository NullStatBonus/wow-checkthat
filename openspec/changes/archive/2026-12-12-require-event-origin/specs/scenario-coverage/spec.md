## ADDED Requirements

### Requirement: Require event origin per delivery
The test runner SHALL accept an event name or an object with a known event and source simulator or injected in an event sequence. It SHALL preserve each requested entry in the matched prefix or missing suffix. A bare name SHALL continue to accept either source.

#### Scenario: Injection bypass
- **WHEN** a test directly fires the combat exit event then exits combat once
- **THEN** only one delivery can satisfy a requirement for two simulator combat exits

#### Scenario: Mixed origins
- **WHEN** an injected bag update reaches an addon before a simulated combat exit
- **THEN** the sequence can require both sources in that order

### Requirement: Separate static event knowledge from delivery
The static probe SHALL check the selected client catalog, distinguish modeled lifecycle events from other catalog names and exclude events from the headline API score.

#### Scenario: Absent event
- **WHEN** an event exists only on another client
- **THEN** the report marks it missing for the selected client

#### Scenario: Known event
- **WHEN** an event appears in the catalog outside the modeled lifecycle
- **THEN** catalog presence alone earns no measured delivery credit
