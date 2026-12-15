## ADDED Requirements

### Requirement: Separate visual instructions from automatic checks
The handoff SHALL show the selected cards' player instructions and expected results separately from labeled required assertions.

#### Scenario: Resume a visual card
- **WHEN** the automatic checks have finished but the player has not reviewed the selected row
- **THEN** the guide describes the remaining visual decision without repeating the initial install or selection action

#### Scenario: A packaged guide loses an expected result
- **WHEN** a RowCheck guide omits or changes the expected result for either client
- **THEN** the toolkit check rejects the guide
