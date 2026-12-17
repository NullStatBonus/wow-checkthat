## ADDED Requirements

### Requirement: Replay explicit edit mode layout pairs
The level 9 harness SHALL import independent copies of supplied layouts and flag unknown imports or unmatched exports as missing evidence.

#### Scenario: Layout settings change after import
- **WHEN** an addon changes a nested setting without supplying a corresponding export string
- **THEN** export returns an empty string and another import returns the original settings

### Requirement: Display, input and store fixture actions
The harness SHALL use the active fixture for display commits, supported binding commands, build options, store availability, Era product selection and Forever account preferences.

#### Scenario: Restart graphics before committing the window
- **WHEN** a settings commit requests both operations
- **THEN** the graphics restart listener sees the restart before the window snapshot changes

#### Scenario: Select an unavailable product
- **WHEN** an Era choice lists a disabled product
- **THEN** requesting that product leaves the choice pending
