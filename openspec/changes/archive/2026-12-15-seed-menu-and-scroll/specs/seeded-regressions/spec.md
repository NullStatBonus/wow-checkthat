## ADDED Requirements

### Requirement: Detect premature menu cleanup and incorrect viewport restoration
The defect suite SHALL verify the callback and scroll state on both clients and require each broken case to fail its intended assertion.

#### Scenario: Dropdown opened
- **WHEN** the addon binds its close callback to OnShow
- **THEN** the premature callback fails the assertion before the list closes

#### Scenario: Correct selection with an incorrect offset
- **WHEN** the addon saves row 12 but restores the view one row too high
- **THEN** the saved selection still passes and the restored offset fails at 168 instead of 192
