## ADDED Requirements

### Requirement: Guild calendar and client context fixtures
Level 9 SHALL support read-only running macro context, kiosk availability and guild calendar notifications on both clients.

#### Scenario: Personal calendar edit
- **WHEN** a replacement calendar changes a personal event without affecting any guild entry or position
- **THEN** the guild news listener receives no change notification

#### Scenario: Guild event removal
- **WHEN** a replacement calendar removes the last guild event
- **THEN** the listener reads zero guild events during the callback
