## ADDED Requirements

### Requirement: Check required addon decisions independently of native evidence

The offline suite SHALL distinguish mock score decisions, simulated bank refreshes and injected legacy delivery. These regressions SHALL leave native scoring and legacy trigger confidence unchanged.

#### Scenario: Era team scores
- **WHEN** an addon compares asymmetric team results after a score update
- **THEN** the regression distinguishes a close result, a shutout and swapped teams, without attributing supplied scores to the game

#### Scenario: Forever bank tab purchase
- **WHEN** a tab is purchased in a simulated bank
- **THEN** a listener sees the new tab exactly once before any injection, and a separately injected legacy callback can exercise that handler again
