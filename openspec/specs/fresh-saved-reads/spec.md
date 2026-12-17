# fresh-saved-reads Specification

## Purpose
Recognize expected first-use reads in addon tests.

## Requirements

### Requirement: Account for observed initialization only
Confidence SHALL keep raw nil reads and discount only a single unseeded read of an own saved variable initialized during first login.
#### Scenario: Fresh data
- **WHEN** an addon initializes its own account or character data at first login
- **THEN** its expected nil read alone does not lower confidence
#### Scenario: Conflicting reads
- **WHEN** a read is unexplained in any load, case or file
- **THEN** the name still lowers confidence
