## ADDED Requirements

### Requirement: Capture transient atlas and PvP requests
Level 9 SHALL record atlas debug names on both clients, eligible rated arena requests on Forever and prior PvP talent IDs on Forever with legacy actions enabled.

#### Scenario: Inspect an atlas
- **WHEN** the debug command receives a single nonempty atlas name
- **THEN** the snapshot exposes the name and retains existing simulated clipboard text

#### Scenario: Request a rated arena
- **WHEN** Forever allows rated arenas and an addon calls JoinArena without arguments
- **THEN** the rated request identifies the arena and queue membership stays unchanged

#### Scenario: Reload after requesting removal
- **WHEN** a Forever addon requests removal of a PvP talent and reloads
- **THEN** the request trace clears and available points stay unchanged
