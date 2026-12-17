## ADDED Requirements

### Requirement: Bounded Forever inventory observations
The focused slot reader SHALL restrict item identity checks to the first backpack slot and omit the GUID. The focused link reader SHALL require the level 10 profile and all 18 fixed samples.

#### Scenario: Unrelated backpack item
- **WHEN** the first slot lacks a Hearthstone
- **THEN** the focused reader skips item identity lookup and retains independent spell readings

#### Scenario: Missing link
- **WHEN** one fixed link is missing
- **THEN** the probe leaves the group open for retry
