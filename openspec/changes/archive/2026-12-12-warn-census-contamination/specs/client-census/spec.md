## ADDED Requirements

### Requirement: Warn about other loaded addons
The command SHALL check loaded companions at start and completion without blocking a diagnostic capture or listing names in chat.

#### Scenario: Late addon load
- **WHEN** another addon loads during the walk
- **THEN** completion warns that other addons are loaded and still records the census

#### Scenario: Unknown list
- **WHEN** the client cannot report loaded addons
- **THEN** the player sees that the list could not be checked
