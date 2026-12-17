## ADDED Requirements

### Requirement: Keep client-specific result positions for populated queries
The level 9 runner SHALL preserve client-specific field positions and trailing nils for modeled profession, specialization, talent, quest, spell and battlefield queries.

#### Scenario: Profession position differs from skill index
- **WHEN** a populated Forever profession list has primary indices six and seven
- **THEN** the first two of seven results identify those rows and the information query uses the returned indices

#### Scenario: Era quest ID is hidden
- **WHEN** an Era quest has an ID and the display flag is false
- **THEN** the eighth result contains the ID and the tenth result is false

#### Scenario: Specialization changed
- **WHEN** a character changes class or the test supplies a different talent tree
- **THEN** recorded role and primary stat values for an unrelated specialization do not follow the change
