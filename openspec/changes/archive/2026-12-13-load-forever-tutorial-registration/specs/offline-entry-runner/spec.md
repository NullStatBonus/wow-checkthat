## ADDED Requirements

### Requirement: Tutorial registration independent of the vendor
Level 9 SHALL keep account and character tutorial flags independent and load Forever registration from matching source without activating the vendor.

#### Scenario: Completed and open tutorials
- **WHEN** only the journal introduction remains open and the Trading Post is unavailable
- **THEN** registration adds the journal watcher and skips completed watchers
- **AND** stopping the watcher removes its tab callback

#### Scenario: Fresh account state
- **WHEN** either client sets and clears bit 32 in an empty account field
- **THEN** the account flag follows those writes and character flags stay unchanged
