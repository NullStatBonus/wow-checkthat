## ADDED Requirements

### Requirement: Interactive scroll controls

Level 9 SHALL apply supported list, dropdown and layout state changes to their backing data on both clients.

#### Scenario: Delegated drop
- **WHEN** a row drag reaches a valid target with reordering enabled
- **THEN** the provider reflects the move and the drag releases its preview before finalization

#### Scenario: Ancestor drop
- **WHEN** a tree drag targets a descendant of the source
- **THEN** the provider retains its hierarchy

#### Scenario: Menu generation
- **WHEN** a hidden settings dropdown generates a selected row
- **THEN** its selection translator is available during initialization

#### Scenario: Resizing and scrolling
- **WHEN** layout or scrolling input updates
- **THEN** simulated child bounds and cursor visibility drive sizing and scroll commands
