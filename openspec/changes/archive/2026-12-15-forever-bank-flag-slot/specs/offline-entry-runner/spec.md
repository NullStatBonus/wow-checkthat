## ADDED Requirements

### Requirement: Configured character bank flag slots on Forever
Level 9 on Forever SHALL deliver BANK_BAG_SLOT_FLAGS_UPDATED with the configured bankFlagSlot when a mapped character bank tab flag changes.

#### Scenario: Mapped tab
- **WHEN** the setter changes a mapped flag
- **THEN** the callback receives the supplied slot and reads the new value before the setter returns
- **AND** a repeated write of the same value emits no further callback

#### Scenario: Invalid mapping
- **WHEN** a Forever snapshot maps an account tab or supplies an invalid slot
- **THEN** the snapshot fails without replacing the prior mapping

#### Scenario: No mapping
- **WHEN** a Forever bag has no bankFlagSlot and its flag changes
- **THEN** the existing bag flag callback receives the bag index
