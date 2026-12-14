## ADDED Requirements

### Requirement: Match and countdown callbacks
The event probe SHALL observe battleground timers, arena visibility and encounter cancellation through addon callbacks.

#### Scenario: Start an encounter during a player countdown
- **WHEN** an encounter starts before a player countdown expires
- **THEN** the listener receives one cancellation without an initiator

#### Scenario: Enter a timed battleground
- **WHEN** the player enters a battleground with a configured start timer
- **THEN** the listener receives the entry and timer events with the configured durations
