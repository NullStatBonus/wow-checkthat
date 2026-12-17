## ADDED Requirements

### Requirement: Route incoming messages locally
Level 9 SHALL route supported incoming chat and addon messages through existing client state, preserve outgoing capture without loopback and keep accepted lines across reload.

#### Scenario: Prefix subscription
- **WHEN** a packet arrives with a prefix the client has not registered
- **THEN** no addon message callback fires

#### Scenario: Chat visibility
- **WHEN** a display filter suppresses a received line
- **THEN** the original message remains available to raw event handlers and chat line queries

#### Scenario: Group routing
- **WHEN** the group roster identifies a sender as leader
- **THEN** the selected group type and category determine the leader event

#### Scenario: Reload
- **WHEN** a test reuses a packet table for distinct messages and reloads
- **THEN** each accepted line retains its original values without another delivery
