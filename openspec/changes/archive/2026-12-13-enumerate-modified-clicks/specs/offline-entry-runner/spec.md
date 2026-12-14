## ADDED Requirements

### Requirement: Modified click enumeration and Meta keys

Level 9 SHALL enumerate the selected client's modified click declarations independently of binding overrides.

#### Scenario: Client XML

- **WHEN** a source tree provides Vanilla and Camelot modified clicks
- **THEN** each client uses its own declaration order and defaults and ignores commented entries

#### Scenario: Rebinding

- **WHEN** an addon changes a modified click key
- **THEN** its enumeration index remains stable and a fresh run retains the original default

#### Scenario: Held Meta keys

- **WHEN** a fixture holds either left or right Meta
- **THEN** that side, the aggregate Meta query and a META modified click are active until the fixture releases the key
