## ADDED Requirements

### Requirement: Settings writes and callback delivery
Level 9 SHALL preserve saved false values, expose pending Apply changes and notify registered callback owners even on equal writes.

#### Scenario: Pending false
- **WHEN** a true setting receives a pending false value
- **THEN** the getter returns false and the saved table retains true until commit

### Requirement: World map provider events and pins
Level 9 SHALL forward subscribed events to providers, place declared pins from their normalized positions and record successfully dispatched addon provider handlers in scenario evidence.

#### Scenario: Shared event
- **WHEN** one provider explicitly unregisters before removal
- **THEN** the other registered provider still receives the event

#### Scenario: Test-only provider
- **WHEN** only a test helper receives a map event
- **THEN** it cannot satisfy an addon event requirement

#### Scenario: Pin template
- **WHEN** an XML template supplies the map pin mixin and the canvas has dimensions
- **THEN** normalized coordinates produce scale-adjusted offsets from the top left
