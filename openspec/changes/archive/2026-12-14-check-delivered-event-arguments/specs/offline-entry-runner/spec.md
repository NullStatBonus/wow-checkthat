## ADDED Requirements

### Requirement: Level 9 character callback arguments
The level 9 simulator SHALL supply the active power token, full aura refresh data on replacement and timer expiry, guild update and gossip close flags, channel stop identity, explicit item placement cursor transition and client-specific roll message fields.

#### Scenario: A channel ends
- **WHEN** a configured channel ends without an interrupter
- **THEN** the stop callback retains the supplied cast identity and a nil interruption argument before any supplied bar ID

#### Scenario: A random roll reaches chat
- **WHEN** a valid local roll generates a system message
- **THEN** Era sends 17 arguments and Forever includes an eighteenth Discord metadata table
