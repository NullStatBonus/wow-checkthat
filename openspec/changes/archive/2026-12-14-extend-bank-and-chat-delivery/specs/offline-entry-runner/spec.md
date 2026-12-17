## ADDED Requirements

### Requirement: Bank, minimap and server message delivery
Level 9 SHALL use shared bank state, main minimap zoom and typed inbound lines for callback delivery.

#### Scenario: Era bank slot
- **WHEN** the next slot has a configured affordable price and the bank is open with capacity
- **THEN** purchase debits the purse once and updates the slot count before notification

#### Scenario: Minimap zoom
- **WHEN** the main minimap zoom changes
- **THEN** its zero-argument event sees the new value

#### Scenario: Account whisper
- **WHEN** a fixture supplies a valid account whisper
- **THEN** its account ID arrives in argument 13 and line history retains its text
