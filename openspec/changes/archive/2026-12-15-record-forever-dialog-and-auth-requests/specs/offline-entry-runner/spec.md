## ADDED Requirements

### Requirement: Record Forever dialog and authentication requests
Level 9 SHALL expose the request arguments of configured prototype dialogs and capture Discord refresh intent on enabled authorized Forever fixtures.

#### Scenario: Select an unknown dialog option
- **WHEN** an addon requests an option outside the configured indices for that instance
- **THEN** the request stays unresolved and the recorded list stays unchanged

#### Scenario: Remove a configured dialog
- **WHEN** an addon requests removal after choosing an available option
- **THEN** the trace retains the requests in order and the fixture controls dialog lifetime

#### Scenario: Refresh an authorized account
- **WHEN** an enabled authorized fixture receives a zero-argument refresh
- **THEN** the request flag is set and the account identity and authorization stay unchanged
