## ADDED Requirements

### Requirement: Combat and interface transitions reach listeners

The observer SHALL use state changes and journal calls for companion, interface and combat callbacks.

#### Scenario: A cooldown override changes on Forever

- **WHEN** a snapshot changes a base spell's override
- **THEN** a listener receives the base spell ID and its new override
