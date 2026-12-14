## ADDED Requirements

### Requirement: Distinguish explicit incoming message coverage
The fixture report SHALL list names reached exclusively through inbound chat and addon messages and compute a second share without them.

#### Scenario: Incoming packet
- **WHEN** the fixture receives a message only because the scenario supplied an incoming packet
- **THEN** the event contributes to overall receipt and does not increase the share that excludes inbound messages
