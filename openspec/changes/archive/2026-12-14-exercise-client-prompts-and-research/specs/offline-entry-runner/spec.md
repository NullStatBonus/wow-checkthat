## ADDED Requirements

### Requirement: Pending prompts and item selections

Level 9 SHALL tie a live prompt to its source snapshot and a pending bind conversion to the selected item.

#### Scenario: The original prompt expires after a replacement

- **WHEN** a replacement snapshot supersedes a prompt before its timer fires
- **THEN** the obsolete timer cannot deliver a timeout for the replacement

#### Scenario: A bag slot changes

- **WHEN** another item replaces the pending item before the player accepts
- **THEN** the replacement remains unchanged

### Requirement: Research and group selection state

The harness SHALL keep research branch IDs distinct from list indices and respect finder access when processing backfill.

#### Scenario: A party matches but the finder is disabled

- **WHEN** the party ID matches an offer on a client with the dungeon finder disabled
- **THEN** the offer is unavailable and cannot start backfill
