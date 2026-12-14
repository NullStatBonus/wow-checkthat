## ADDED Requirements
### Requirement: Observe unit and combat state changes
The harness SHALL deliver unit, vehicle, combat, role and PvP transitions through fixture changes and actions.

#### Scenario: Reorder a party
- **WHEN** an existing party member changes slot and leaves range
- **THEN** the range callback identifies the new slot and reports false

#### Scenario: Enter combat from two sources
- **WHEN** a player fixture overlaps a combat lockdown
- **THEN** the listener receives one combat start and one end after both sources clear

#### Scenario: Enter a vehicle
- **WHEN** a vehicle entry fixture becomes active
- **THEN** both entering and entered callbacks carry the seven documented arguments
