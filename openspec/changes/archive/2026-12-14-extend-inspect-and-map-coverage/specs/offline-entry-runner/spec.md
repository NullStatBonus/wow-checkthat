## ADDED Requirements

### Requirement: Map refresh and signed remainder parity
Level 9 SHALL expose the selected map to quest refresh listeners and preserve the dividend sign for nonzero integer remainders.

#### Scenario: A different map becomes current
- **WHEN** an Era or Forever addon selects a map and calls QuestPOIUpdateIcons
- **THEN** a QUEST_POI_UPDATE listener can read the current map and its quest pins

#### Scenario: Negative dividend
- **WHEN** an addon calls bit.mod with negative seven and positive three
- **THEN** the result is negative one

### Requirement: Inspect and queue results follow client fixtures
Level 9 SHALL scope arena data to a ready inspection and emit social queue updates for changed groups only when fixture support is enabled.

#### Scenario: Inspection cleared
- **WHEN** a test clears inspection after reading a bracket
- **THEN** the previous rating is unavailable

#### Scenario: Explicit social group change on Era
- **WHEN** an enabled social queue fixture gains a group with a new queue entry
- **THEN** listeners receive its GUID and added count without installing Quick Join APIs
