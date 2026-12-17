## ADDED Requirements

### Requirement: Unit menu actions and widget rows follow current fixture state

Level 9 SHALL use current group, social and widget data to resolve menu choices and refresh rows on both client tracks.

#### Scenario: Demote a raid assistant

- **WHEN** a leader demotes an assistant with a main tank assignment through the raid menu
- **THEN** both the assistant and main tank flags clear on that member

#### Scenario: Opt out of loot

- **WHEN** a player chooses to pass on loot
- **THEN** the selection and menu title reflect the choice within that client

#### Scenario: Distinguish dungeon difficulty overrides

- **WHEN** the third dungeon button supplies its difficulty
- **THEN** Era returns 8 and Forever returns 23

#### Scenario: Compare raid difficulties

- **WHEN** the journal maps a selected difficulty to a base ID
- **THEN** the raid comparison matches that base ID and rejects a different one

#### Scenario: Refresh social controls

- **WHEN** a menu changes a mute setting
- **THEN** the control reflects its target and releases its event listeners when removed

#### Scenario: Recycle a widget row

- **WHEN** a texture and text row resets
- **THEN** pending effects from the previous contents are cleared
