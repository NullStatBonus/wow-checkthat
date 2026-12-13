## ADDED Requirements

### Requirement: Reviewed source popup callbacks

Level 9 SHALL record direct calls to reviewed empty Blizzard popup callbacks as defaults under their full path and retain their return count.

#### Scenario: Empty popup cancel callback

- **WHEN** addon code calls the empty nonrefundable purchase cancel callback from Blizzard source
- **THEN** it returns no values and records a default for the dialog's OnCancel path

#### Scenario: Changed callback

- **WHEN** the installed dialog defines a nonempty callback at a reviewed path
- **THEN** the observer leaves the callback intact and does not classify it as an empty hook
