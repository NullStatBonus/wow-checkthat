## ADDED Requirements

### Requirement: Load-on-demand bootstrap scope

With matching Forever UI source the runner SHALL load the reviewed bootstrap scripts without starting their panel bodies.

#### Scenario: Mixed TOC

- **WHEN** a reviewed bootstrap addon lists tagged scripts, excluded files and ordinary panel files
- **THEN** only the tagged entries allowed for the active game enter the source index

#### Scenario: Missing macro addon

- **WHEN** the macro panel load request fails
- **THEN** the stock entry point leaves the panel closed

#### Scenario: Tray layout

- **WHEN** stock status frames change visibility
- **THEN** the tallest participating frame offsets default buffs and custom positions stay fixed
