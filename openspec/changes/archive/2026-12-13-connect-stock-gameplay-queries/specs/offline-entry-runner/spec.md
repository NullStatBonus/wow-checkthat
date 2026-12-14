## ADDED Requirements

### Requirement: Native state for loaded gameplay callbacks
The level 9 runner SHALL supply movie, account, aura and stance queries from current scenario records and record eligible toy and occupied action requests.

#### Scenario: Movie progress and playback
- **WHEN** a movie preload is canceled
- **THEN** the progress flag clears without losing downloaded bytes
- **AND** stopping an opening cinematic preserves an active movie summary

#### Scenario: Local identity
- **WHEN** a character GUID belongs to a seeded local game account
- **THEN** it identifies the local account without becoming a Battle.net account GUID

#### Scenario: Filtered aura cancellation
- **WHEN** a noncancelable buff precedes a removable buff in the filtered list
- **THEN** canceling the first index leaves both buffs intact

#### Scenario: Change stance
- **WHEN** the requested stance is available and off cooldown
- **THEN** its index, ID and active flag agree and the change emits a form update

#### Scenario: Action requests
- **WHEN** a test requests an owned usable toy or an occupied action slot
- **THEN** the request is recorded without executing protected clicks
- **AND** an empty slot or unavailable toy adds no request
