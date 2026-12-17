## ADDED Requirements

### Requirement: Virtual lists and widget state
Level 9 SHALL model tree and range providers, item buttons, region math and frame script dispatch without a UI checkout.

#### Scenario: A branch collapses
- **WHEN** an addon excludes collapsed descendants from a query
- **THEN** the parent remains visible and full traversal retains its children

#### Scenario: An item button has a lowercase icon
- **WHEN** an addon sets its texture
- **THEN** the actual icon receives the texture before a guessed child can hide it

### Requirement: Idle result calibration
Level 9 SHALL distinguish empty returns, nil positions and typed state when comparing the current censuses with CTProbe.

#### Scenario: No PvP achievement
- **WHEN** the Forever fixture has no season reward achievement
- **THEN** its reward achievement query returns zero results

#### Scenario: Different quest capacities
- **WHEN** the default fixture queries total and accepted quest limits
- **THEN** it receives 25 and 20 on Era and 175 and 40 on Forever
