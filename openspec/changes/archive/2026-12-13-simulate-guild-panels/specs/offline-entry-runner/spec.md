## ADDED Requirements

### Requirement: Guild controls and member records

The level 9 simulator SHALL route supported guild controls to the selected guild and rank on both clients.

#### Scenario: Saving bank permissions

- **WHEN** the guild leader saves permissions without a replacement rank name
- **THEN** the name remains intact and the permissions follow the rank through moves and adjacent deletions

#### Scenario: Switching editor modes

- **WHEN** the user switches from a guild message to guild information
- **THEN** the editor loads the new text and removes the message submission handler for Enter

#### Scenario: News and rewards

- **WHEN** the guild panel reads news or rewards
- **THEN** the visible rows use the current filters and guild records

#### Scenario: Single preference change

- **WHEN** the client supports preferred play settings and submits a change to one choice with zero for the other
- **THEN** the unchanged choice and its timestamp remain intact
