## ADDED Requirements

### Requirement: Transaction controls and client state

Level 9 SHALL preserve client-specific transaction arguments and update supported map, player and combat alert controls from current state.

#### Scenario: Reuse a purchase dialog for a deposit

- **WHEN** a player opens a deposit after confirming a purchase
- **THEN** the purchase total is hidden and Enter submits the entered amount in copper

#### Scenario: Cancel pending equipment

- **WHEN** a pending equipment dialog closes
- **THEN** the cancellation receives the slot number from the client-specific payload

#### Scenario: Preview an alert on Forever

- **WHEN** a sound preview includes a spoken label
- **THEN** the sound request waits for the speech completion event
