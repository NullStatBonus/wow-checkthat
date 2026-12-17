## ADDED Requirements

### Requirement: Social and voice listener delivery
The event probe SHALL observe voice activity and account message delivery through registered listeners and separate inbound traffic from other triggers.

#### Scenario: Receive a Battle.net addon whisper
- **WHEN** an inbound account whisper matches a registered prefix
- **THEN** the addon receives the prefix, text, distribution and numeric sender ID

#### Scenario: Move a voice member between list positions
- **WHEN** the fixture reorders members without changing their IDs or activity
- **THEN** the listener receives no spurious membership or activity changes
