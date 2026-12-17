## ADDED Requirements

### Requirement: Census-scoped Lua library extensions

Level 9 SHALL install client-listed library extensions before stock scripts load and keep the host allocation helper private.

#### Scenario: Sparse table on Forever

- **WHEN** table.getcountinfo inspects a table with keys 1, 7 and a string
- **THEN** it returns 3 entries, 2 positive integer keys and a maximum positive key of 7

#### Scenario: Literal substring on Forever

- **WHEN** string.contains searches for a period in a string of letters
- **THEN** it returns false

#### Scenario: Extrapolation on Forever

- **WHEN** math.remap maps 15 from the range 0 through 10 to 20 through 30
- **THEN** it returns 35
