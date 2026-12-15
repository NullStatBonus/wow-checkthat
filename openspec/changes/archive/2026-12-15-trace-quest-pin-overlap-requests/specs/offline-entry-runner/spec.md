## ADDED Requirements

### Requirement: Quest pin overlap request history
Level 9 SHALL record ordered calls to SetPOIIconOverlapDistance and SetPOIIconOverlapPushDistance on both clients only when quests.tracePOIOverlap is true and the sole argument is a nonnegative integer.

#### Scenario: Addon sets both distances
- **WHEN** a test enables tracing and calls both setters
- **THEN** poiOverlapRequests contains each API name and index in call order without moving pins or firing a quest update

#### Scenario: Reset or reload
- **WHEN** the character resets or reloads
- **THEN** the previous requests are absent
