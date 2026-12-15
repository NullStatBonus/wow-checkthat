## ADDED Requirements

### Requirement: Shared native catalog and pet changes
Level 9 SHALL publish updated cooldown and transmog catalogs before callbacks on both clients and signal explicit pet tree changes.

#### Scenario: Same pet changes tree
- **WHEN** two snapshots give different tree names for the same pet GUID
- **THEN** the listener receives one PET_SPECIALIZATION_CHANGED with no arguments
