## ADDED Requirements

### Requirement: Shared native actions use current merchant, social and quest state

Level 9 SHALL resolve the supported actions from the current client fixture in both packaged and source-backed runs.

#### Scenario: Competing purchases require the same token

- **WHEN** two queued purchases each require the only token available
- **THEN** one purchase consumes the token and charges gold once

#### Scenario: Sell part of a stack

- **WHEN** a player sells a split stack from the cursor
- **THEN** only the split quantity enters buyback and the remaining quantity stays in the bag

#### Scenario: Select a friend

- **WHEN** a selected friend moves in the roster
- **THEN** selection follows the account ID

#### Scenario: Change channel permissions

- **WHEN** a channel owner grants moderator access to a member
- **THEN** the roster and local channel notices reflect the change

#### Scenario: Expire a task

- **WHEN** a timed task expires
- **THEN** it no longer supplies active task progress and zone data
