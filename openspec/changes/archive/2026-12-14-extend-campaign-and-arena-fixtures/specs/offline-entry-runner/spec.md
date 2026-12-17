## ADDED Requirements

### Requirement: Explicit campaign and collection replies
Level 9 SHALL isolate returned campaign and collection rows from stored data and distinguish unavailable campaign replies from empty lists.

#### Scenario: Empty campaign
- **WHEN** Forever requests lore for a campaign with an explicit empty list
- **THEN** the listener receives the campaign ID and an empty list

#### Scenario: Missing lore
- **WHEN** a campaign lacks lore data
- **THEN** the request sends no reply

#### Scenario: Pending activities cleared
- **WHEN** an addon clears pending activity IDs
- **THEN** the next pending list is empty and tracked activities retain their progress
