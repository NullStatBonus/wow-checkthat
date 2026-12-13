## ADDED Requirements

### Requirement: Load isolated combat log menu definitions
The source-enabled level 9 loader SHALL connect the client combat log menus to existing filters without executing combat log startup.

#### Scenario: A menu changes the selected filter
- **WHEN** a test selects a filter and toggles a message type through the stock menus
- **THEN** the selected filter and its event list reflect those actions on both clients

#### Scenario: An incomplete menu section
- **WHEN** the expected section boundary is absent
- **THEN** the loader skips that file and keeps existing handlers
