## ADDED Requirements

### Requirement: Independent conversation observations
The focused watch SHALL distinguish quest windows from gossip menus. Replay SHALL check each profile separately and require a zero-option gossip menu with quests to satisfy the quest-only case.

#### Scenario: Vendor with available quest
- **WHEN** one profile sees a vendor choice with a quest and another sees only choices
- **THEN** both observations replay as options and neither supplies quest-only evidence

### Requirement: Forever watch profile calibration
Replay SHALL account for character-specific inputs and check the measured repair quote shape, cleared-slot count and map flags.

#### Scenario: Damaged gear at a non-repair merchant
- **WHEN** the Forever character visits an open merchant without repair service while wearing damaged equipment
- **THEN** the repair cost query returns a single zero

#### Scenario: One cleared loot slot
- **WHEN** the Forever loot window closes after its only slot was cleared
- **THEN** the slot count remains one inside the close event and returns to zero afterward
