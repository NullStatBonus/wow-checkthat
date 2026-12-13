## ADDED Requirements

### Requirement: Shared panel actions track their underlying records

Level 9 SHALL apply supported raid, chat, spell search and inventory actions to the matching records on each client.

#### Scenario: Raid role assignment
- **WHEN** a member receives a main tank assignment
- **THEN** its one-based roster entry and role sorting reflect the assignment

#### Scenario: Atomic layout
- **WHEN** a block exceeds the remaining row width
- **THEN** layout retries on a fresh row without repeatedly wrapping an oversized block

#### Scenario: Chat window selection
- **WHEN** a message group is toggled
- **THEN** the selected window's subscriptions change independently of speech preferences

#### Scenario: Spell search refresh
- **WHEN** a full search runs after the supplied spell slots change
- **THEN** filter results use the updated slots

#### Scenario: Delayed item deletion
- **WHEN** a Forever item GUID expires before the request commits
- **THEN** the replacement stack and unrelated cursor remain intact
