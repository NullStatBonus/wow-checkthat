## ADDED Requirements

### Requirement: Service and progression callback attribution
The event inventory SHALL retain the request or snapshot responsible for each observed service and progression callback.

#### Scenario: Token prompt and refusal
- **WHEN** the probe requests a token in a priced fixture and again with the market disabled
- **THEN** the report separates the confirmation prompt from the disabled result

#### Scenario: Recruitment support is unavailable
- **WHEN** matching build evidence reports that the recruitment system is unsupported
- **THEN** the report defers the limits response without hiding the availability signal or counting a delivered event
