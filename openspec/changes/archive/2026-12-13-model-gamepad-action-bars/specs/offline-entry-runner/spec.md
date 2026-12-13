## ADDED Requirements

### Requirement: Forever gamepad controls retain page and flyout state

Level 9 SHALL distinguish standard gamepad storage from reserved positions and the possess page on Forever.

#### Scenario: Resolve a reserved button

- **WHEN** a caller requests storage for a button in positions five through eight
- **THEN** no action slot is returned and position nine immediately follows position four in storage

#### Scenario: Skip an unavailable special page

- **WHEN** the player changes pages backward from the first page without an available possess page
- **THEN** the last standard page becomes current

#### Scenario: Replace a flyout

- **WHEN** a second button opens a flyout
- **THEN** the first popup resumes inheriting alpha and only the second ignores parent alpha

### Requirement: Local module imports stay in the importing addon

Level 9 SHALL resolve dotted relative module names from successful exports in the importing file's directory or its descendants.

#### Scenario: A nested file imports a sibling

- **WHEN** the addon root and a child directory both export a utility with the same name
- **THEN** an import from the child resolves the sibling and cannot traverse to the parent
