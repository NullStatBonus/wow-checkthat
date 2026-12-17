## ADDED Requirements

### Requirement: Inline slash command inventory

Coverage SHALL include the first word of a literal compared directly with the first parameter of an inline SlashCmdList handler.

#### Scenario: Multiword command

- **WHEN** the handler compares msg with "gaps watch" and "gaps stop"
- **THEN** the inventory includes gaps once

#### Scenario: Unrelated branches

- **WHEN** comparisons with msg appear only outside the handler or in a nested function
- **THEN** the inline handler scan excludes those comparisons
