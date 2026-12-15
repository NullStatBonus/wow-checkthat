## ADDED Requirements

### Requirement: Arena and barber transitions
Coverage SHALL observe arena cooldown and barber visit changes through addon callbacks on both clients.

#### Scenario: Repeated visit state
- **WHEN** the fixture updates an already open barber visit
- **THEN** the listener receives no duplicate open event

#### Scenario: Spectator cooldown changes
- **WHEN** a spectator receives a changed arena cooldown timer
- **THEN** the fixture delivers the affected unit and a general cooldown update
