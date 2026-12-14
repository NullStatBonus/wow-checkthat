## ADDED Requirements
### Requirement: Dialog and document fixtures
Level 9 SHALL expose the active tabard quote and save state, widget prompt actions and the open book layout.

#### Scenario: Save a tabard
- **WHEN** a model saves an eligible tabard
- **THEN** the pending event fires and another save is unavailable

#### Scenario: Acknowledge a display
- **WHEN** a widget prompt receives acknowledgement
- **THEN** the prompt stays active until closed

#### Scenario: Turn a full page
- **WHEN** the player turns a page in a full-page book
- **THEN** the layout flag remains true until the book closes

### Requirement: Account and group callbacks
The harness SHALL track connected account transitions by ID and report party countdown initiators by GUID.

#### Scenario: Reorder accounts
- **WHEN** an updated friend list changes only the order
- **THEN** no online or offline notifications fire

#### Scenario: Receive an invitation
- **WHEN** a new request appears after initialization
- **THEN** its callback identifies the inviting account

#### Scenario: Start a group countdown
- **WHEN** a grouped player starts a countdown
- **THEN** the listener receives the GUID, remaining time, total time, chat flag and player name
