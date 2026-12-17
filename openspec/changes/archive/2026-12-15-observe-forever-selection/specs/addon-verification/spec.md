## ADDED Requirements

### Requirement: Observe Forever selection and Macros without bulk loading

CTProbe SHALL report run-scoped evidence for the Forever selection and Macros plan on Forever 71427 without loading addons or reading macro contents.

#### Scenario: A yellow target precedes the Macros action

- **WHEN** a fresh qualifying friendly NPC selection occurs before the Macros window opens
- **THEN** the probe records both reaction directions and the later selection card accepts this run's fact

#### Scenario: The panel starts unloaded

- **WHEN** the stock Macros addon starts unloaded
- **THEN** the panel fact requires its load event, both loaded flags and the shown frame under UIParent

#### Scenario: The run ends

- **WHEN** the matching run ends
- **THEN** the probe stops checking the panel and target changes
