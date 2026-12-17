## ADDED Requirements

### Requirement: Character data and input language fixtures
Level 9 SHALL use supplied profession, tabard, visibility and input data and retain stock Mac registration gates. Forever SHALL support quest item ranges, contribution costs, upgrade queries and master roll cancellation.

#### Scenario: Cancel a roll
- **WHEN** a test cancels an active master roll by loot slot
- **THEN** the roll ends and the item stays in the slot

#### Scenario: Toggle one edit box
- **WHEN** a test configures an alternate input language and toggles one box
- **THEN** that box reports the new language before its callback and other boxes keep their language
