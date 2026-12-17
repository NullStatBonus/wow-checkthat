## ADDED Requirements

### Requirement: Spellbook and layout controls retain current state

Level 9 SHALL model supported spellbook, tooltip, edit mode and cooldown layout handlers using the active client surface.

#### Scenario: Replace pooled status bars

- **WHEN** the caller shows a new status bar without text after adding two labeled bars
- **THEN** one active bar remains and its label is empty

#### Scenario: Size an embedded tooltip

- **WHEN** an addon changes the embedded item's GetSize result
- **THEN** the padding calculation uses the returned dimensions

#### Scenario: Distinguish quest reward types

- **WHEN** the caller requests a choice reward in an embedded tooltip
- **THEN** Forever reads the choice and Era uses the fixed reward at that index

#### Scenario: Reject a sixth layout

- **WHEN** Forever checks the layout limit and all five slots are in use
- **THEN** the add operation leaves the existing layouts unchanged
