## ADDED Requirements

### Requirement: Action slot queries preserve native field positions and timer types

Level 9 SHALL preserve the observed idle cooldown flags and the result positions read by both pinned action bars.

#### Scenario: A carried item leaves inventory
- **WHEN** the last copy leaves and no explicit timer exists
- **THEN** the container cooldown flag is numeric zero and the Forever item cooldown flag is boolean false

#### Scenario: A pet command and a stance are configured
- **WHEN** an addon reads the pet command and stance
- **THEN** pet range flags occupy positions eight and nine and the stance spell ID occupies position four
