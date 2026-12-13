## ADDED Requirements

### Requirement: Catalog, delve, soulbind and weekly reward state

Level 9 SHALL resolve supported catalog, delve, soulbind and weekly reward calls from isolated fixture state.

#### Scenario: Pending purchase
- **WHEN** a supported product purchase is requested
- **THEN** it stays local and cannot authorize payment

#### Scenario: Contextual preview
- **WHEN** an item has distinct delve preview contexts
- **THEN** each query selects its own variant

#### Scenario: Pending conduit
- **WHEN** a conduit change is staged
- **THEN** installed data remains separate until commit

#### Scenario: Read-only chest
- **WHEN** the player opens a preview without a chest interaction
- **THEN** a claim cannot consume the available reward
