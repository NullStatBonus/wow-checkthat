## ADDED Requirements

### Requirement: Read a Forever Remix artifact snapshot
Level 9 SHALL expose explicit Forever artifact state without activating a season. It SHALL preserve documented optional return positions and isolate returned art from stored values.

#### Scenario: Clear the panel selection
- **WHEN** an addon clears a selected artifact
- **THEN** the current item, art, specialization and tree are absent while slot and camera queries retain their results

#### Scenario: Reject a malformed snapshot
- **WHEN** a replacement contains an invalid slot value
- **THEN** the runner rejects it before changing the previous snapshot
