## ADDED Requirements

### Requirement: Dialog and control state follows the current selection

Level 9 SHALL use current choices for quest, resurrection, pet bar, settings and shared input controls on both clients.

#### Scenario: Change a quest reward before confirmation

- **WHEN** the reward selection changes while a confirmation is open
- **THEN** accepting submits the current reward choice

#### Scenario: Lose a resurrection option

- **WHEN** a player clicks a self-resurrection choice that is no longer usable
- **THEN** the dialog requests release instead of using the stale choice

#### Scenario: Wait for a resurrection decision

- **WHEN** a resurrection offer without a timer has an available self-resurrection option
- **THEN** the decline button stays disabled for one second
