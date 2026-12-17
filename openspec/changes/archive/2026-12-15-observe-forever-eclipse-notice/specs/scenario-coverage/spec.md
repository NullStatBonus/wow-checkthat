## ADDED Requirements

### Requirement: Incoming trigger attribution
The event report SHALL exclude events observed exclusively through incoming- triggers from independent delivery credit.

#### Scenario: Mixed sources
- **WHEN** an incoming notice and an independent action both deliver an event
- **THEN** independent delivery credit remains for that event
