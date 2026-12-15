## ADDED Requirements

### Requirement: Local interaction requests and character notifications
Level 9 SHALL expose vehicle aim, eligible charter offers and Forever world loot requests without performing input or granting outcomes.

#### Scenario: Spell display button forwarding
- **WHEN** the pinned Forever spell display receives either mouse button for a world loot object
- **THEN** the trace preserves the attached unit and left button flag and the object remains available

#### Scenario: Quest criteria update
- **WHEN** a quest fixture supplies a criteria update
- **THEN** the listener receives the quest and tree IDs, description and counts once
