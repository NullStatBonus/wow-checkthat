## ADDED Requirements

### Requirement: Explicit Era PvP requests
Level 9 SHALL record configured Era team, skirmish and rated battleground requests without creating queues. Successful request traces and scheduled PvP responses SHALL report chosen behavior.

#### Scenario: Era arena selection
- **WHEN** a team season has a matching team and JoinArena receives its index followed by two literal ones
- **THEN** the request stores that team index until reload or snapshot replacement

#### Scenario: Era skirmish
- **WHEN** a configured skirmish is requested with a second argument of one
- **THEN** the request records a group and omission of that argument records a solo request

#### Scenario: PvP reply isolation
- **WHEN** a client requests configured PvP rewards and options
- **THEN** the next frame delivers the documented payloads only if the same snapshot remains current
