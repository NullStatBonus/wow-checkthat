## ADDED Requirements
### Requirement: Passive client error observation
When the client provides the error frame display method and secure hooks, CheckThat SHALL observe errors without replacing the global handler.
#### Scenario: Resume and reopen
- **WHEN** a run resumes and another starts
- **THEN** the same observer records one line per error during runs and ignores warnings, locals and idle calls
#### Scenario: Observer unavailable
- **WHEN** registration fails or the observed handler changes
- **THEN** silence cannot establish a clean result without another error source

### Requirement: Background checks during play
CheckThat SHALL continue watching armed checks while a manual card is hidden and the game UI is visible.
#### Scenario: Hidden card
- **WHEN** evidence arrives after the player hides a manual card
- **THEN** the armed background check passes without moving focus or reopening the card
#### Scenario: Later selection
- **WHEN** the player adds a category with background checks
- **THEN** its checks start watching from selection
#### Scenario: Restored row
- **WHEN** the RowCheck run reloads
- **THEN** a background check observes saved selection and a fresh position is measured when the visual step opens
