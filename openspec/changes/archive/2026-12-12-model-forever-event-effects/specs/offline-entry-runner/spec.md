## ADDED Requirements

### Requirement: Observable effects of registered game events

At level 9 the runner SHALL invoke the corresponding Forever handlers after explicit registration and SHALL expose direct unsupported dependencies without exporting internal arguments.

#### Scenario: Nested unsupported call

- **WHEN** an event handler forwards a whisper to a missing implementation
- **THEN** the report identifies that implementation without including the sender or message in the call record

#### Scenario: Spell confirmation timeout

- **WHEN** the client times out a spell confirmation
- **THEN** the handler selects the matching prompt type and spell identifier

#### Scenario: Delayed sale notification

- **WHEN** the token sale handler requests an item whose data is still loading
- **THEN** the message waits for the item name

### Requirement: Shared panel and player state

Level 9 SHALL apply the active panel geometry, visibility settings and resurrection offer state on both clients.

#### Scenario: Scale change

- **WHEN** the active viewport cannot fit an open panel including its extra width
- **THEN** the panel scales to fit and receives a scaled anchor

#### Scenario: Player recovery

- **WHEN** a valid self-resurrection succeeds while another offer is pending
- **THEN** the offer and its timer no longer appear

#### Scenario: Loss of control

- **WHEN** a panel opts out of closing on loss of control
- **THEN** it keeps its active slot when other normal panels close
