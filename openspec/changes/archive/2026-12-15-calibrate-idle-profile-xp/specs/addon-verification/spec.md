## ADDED Requirements

### Requirement: Idle profile calibration and XP thresholds
The idle replay SHALL use the recorded character level and SHALL NOT award binding replay credit. The Forever simulator SHALL use the measured level 2 threshold of 900 for both XP queries and quest rewards unless the fixture supplies a threshold.

#### Scenario: Reward crosses level two
- **WHEN** a Forever player at level 2 with 890 XP earns 25 XP
- **THEN** the player reaches level 3 with 15 XP

#### Scenario: Independent binding profile
- **WHEN** the idle replay runs alone with a different binding count
- **THEN** it can check the idle results without reading or crediting the key binding calibration
