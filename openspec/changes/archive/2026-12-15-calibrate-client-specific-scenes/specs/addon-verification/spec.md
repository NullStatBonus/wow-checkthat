## ADDED Requirements

### Requirement: Apply calibration requirements per client
The candidate gate SHALL require replay of C7, I15 and U10 on both clients and M3 and M4 on Forever.

#### Scenario: Forever waypoint and rule captures
- **WHEN** the candidate has all shared replays but lacks a Forever waypoint or rule replay
- **THEN** verification withholds a successful result without requiring either capture from Era

#### Scenario: False game-rule result
- **WHEN** a game-rule query returns false during a new M4 capture
- **THEN** CTProbe records false separately from a call error and marks the capture as preserving false

#### Scenario: Recorded interface scenes
- **WHEN** chat messages, nameplate settings and helpful auras are replayed
- **THEN** the checks compare timestamp and link structure, default return counts, and the recorded aura fields for that client
