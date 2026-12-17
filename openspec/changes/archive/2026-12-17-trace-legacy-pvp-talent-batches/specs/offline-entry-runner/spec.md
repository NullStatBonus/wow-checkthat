## ADDED Requirements

### Requirement: Trace legacy Forever PvP talent batches
Level 9 SHALL record ordered LearnPvpTalents requests only for Forever with an explicit legacy action fixture. Calls SHALL limit confidence.

#### Scenario: Record a batch
- **WHEN** an addon passes a nonempty sequence of positive integer talent IDs
- **THEN** the fixture records those IDs in order without applying a selection, spending points or emitting talent events

#### Scenario: Invalid sequence
- **WHEN** a batch contains an absent or invalid ID
- **THEN** the entire call remains unsupported and records no request
