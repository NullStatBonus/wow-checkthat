## ADDED Requirements

### Requirement: World and communication fixture transitions
Level 9 SHALL report changed group phases, pet actions, cast identifiers, voice and invitation state. Forever SHALL use supplied phase options and explicit shard transfer outcomes and load the available stock panel bootstraps.

#### Scenario: A transfer deadline passes
- **WHEN** the deadline expires before the fixture reports an outcome
- **THEN** the remaining time is zero and the transfer stays pending

#### Scenario: An invite remains unchanged
- **WHEN** a new snapshot contains the same channel and inviter with different capitalization
- **THEN** the listener receives no duplicate invitation
