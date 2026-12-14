## ADDED Requirements

### Requirement: World bindings and offer state

Level 9 SHALL keep world input, pending targets, merchant projections and current quest offers consistent with their respective fixtures.

#### Scenario: Overlapping movement
- **WHEN** a swimmer releases ascend while holding descend
- **THEN** movement remains active until the last motion key is released

#### Scenario: Merchant filtering
- **WHEN** a Forever filter hides a row
- **THEN** visible item queries and purchases refer to the same remaining rows

#### Scenario: Offer reward selection
- **WHEN** the active offer differs from the selected log entry
- **THEN** the offer reads its own rewards

#### Scenario: Pending target rejection
- **WHEN** an item or quest fails the pending spell target check
- **THEN** the pending spell remains available
