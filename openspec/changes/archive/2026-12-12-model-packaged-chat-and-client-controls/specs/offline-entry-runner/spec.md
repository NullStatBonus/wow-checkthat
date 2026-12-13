## ADDED Requirements

### Requirement: Level 9 shared chat behavior
Level 9 SHALL share chat filter and edit state across current and legacy helpers and apply client-specific argument counts.

#### Scenario: Filter receives a short message tuple
- **WHEN** a chat message ends with a nil argument
- **THEN** Era supplies 14 argument slots and Forever retains the supplied count including the trailing nil

#### Scenario: Draft initialization
- **WHEN** the addon opens chat with a draft and advances one update
- **THEN** the selected edit box contains the draft

### Requirement: Level 9 preset and control state
Level 9 SHALL supply client-specific preset settings and model Forever bag and combat display state without attributing fixture setup to addon actions.

#### Scenario: Inspect presets
- **WHEN** an addon reads preset anchors and settings
- **THEN** the rows match the selected client snapshot

#### Scenario: Initialize controls
- **WHEN** the harness creates chat and container controls before addon use
- **THEN** setup alone records no guessed-frame warnings for the addon
