## ADDED Requirements

### Requirement: Client request traces and optional service snapshots
Level 9 SHALL keep local requests separate from service outcomes and read explicit Forever party and script budget data.

#### Scenario: Inspect a login party
- **WHEN** a hook supplies party invites on Forever
- **THEN** invite index zero returns the first name and inviter GUID without changing matchmaking availability

#### Scenario: Reset CPU counters
- **WHEN** a hook supplies script budget limits and resets CPU usage
- **THEN** the supplied budget limits remain intact

#### Scenario: Request authorization
- **WHEN** an enabled unauthorized account requests Discord authorization
- **THEN** the request is observable and the account stays unauthorized

### Requirement: Pinned pet tooltip parser exports
The Forever loader SHALL expose both private-block parser declarations with their original shared state.

#### Scenario: Parse a pet ability expression
- **WHEN** an addon supplies an ability with an attack stat to the stock parser
- **THEN** the rendered description uses that stat
