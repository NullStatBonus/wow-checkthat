## ADDED Requirements

### Requirement: Party and service callback attribution
Level 9 SHALL distinguish incoming party, trait and service notices from callbacks caused by local query actions.

#### Scenario: Token status and price
- **WHEN** a fixture announces a status change and an addon requests a market price
- **THEN** the listener observes the status notice separately from the price response

#### Scenario: Unchanged confirmation
- **WHEN** consecutive group snapshots contain the same pending confirmation ID
- **THEN** the second snapshot does not repeat the invitation prompt
