## ADDED Requirements

### Requirement: Observe background prerequisites during play
The runner SHALL retry pending background prerequisites while the card is hidden and the game UI is visible. Undo of a background result SHALL preserve foreground focus.

#### Scenario: Late dependency
- **WHEN** a selected background step first becomes eligible after the run starts
- **THEN** the attempt begins at that poll and run-scoped evidence retains its original boundary

#### Scenario: Blocked absence
- **WHEN** a background absence check stays blocked until the run ends
- **THEN** it ends unverified without an attempt

#### Scenario: Character restriction
- **WHEN** a background check has an unmet character exclusion
- **THEN** it becomes inapplicable without moving the foreground step

#### Scenario: Background undo
- **WHEN** the player undoes an automatic background result
- **THEN** the watcher starts a new eligible attempt and keeps the manual card current
