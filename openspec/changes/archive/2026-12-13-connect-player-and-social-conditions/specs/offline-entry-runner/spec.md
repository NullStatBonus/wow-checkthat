## ADDED Requirements

### Requirement: Player conditions and shared action state

The level 9 runner SHALL use current scenario state for control, player warnings, attack buttons, channel invitations and indexed battlefield scores.

#### Scenario: Playtime warning

- **WHEN** the player snapshot changes from partial to exhausted playtime
- **THEN** the partial flag clears and the exhausted warning uses the supplied rest minutes

#### Scenario: Stop attack

- **WHEN** an attack stops
- **THEN** the registered attack buttons clear without changing unrelated repeating actions

#### Scenario: Channel invite response

- **WHEN** the player declines or joins one invited channel
- **THEN** pending invites for other channels remain intact

#### Scenario: Score tab selection

- **WHEN** a faction tab filters the scoreboard
- **THEN** indexed score and stat queries use the same filtered row
