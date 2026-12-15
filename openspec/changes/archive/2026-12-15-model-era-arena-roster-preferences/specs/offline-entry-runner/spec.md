## ADDED Requirements

### Requirement: Era arena season and roster preferences
Level 9 SHALL report explicit Era previous-season and offline roster booleans as chosen and preserve empty-call reporting when unavailable.

#### Scenario: Team format changes
- **WHEN** the previous season used teams and the current one does not
- **THEN** GetPreviousArenaSeasonUsesTeams returns true independently of the current season

#### Scenario: Offline roster switch
- **WHEN** an enabled Era team catalog has an explicit offline preference and the addon changes it
- **THEN** the getter reflects the new boolean without changing selection or emitting a roster update

#### Scenario: Forever snapshot
- **WHEN** a test sets either Era preference on Forever
- **THEN** validation fails and the three Era APIs remain absent
