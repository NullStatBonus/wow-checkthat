## ADDED Requirements

### Requirement: Group headers and tutorial and gamepad callbacks

Level 9 SHALL model group and pet headers on both clients, aura headers on Era and tutorial and gamepad callbacks on Forever.

#### Scenario: Refresh a group

- **WHEN** group membership changes and the caller updates a header
- **THEN** the header orders eligible units and reuses existing children

#### Scenario: Interrupt a tutorial

- **WHEN** the parent shuts down with an active child
- **THEN** the child receives an interruption and deferred completion can run

#### Scenario: Read a modifier delay

- **WHEN** the caller sets a numeric delay and presses a target modifier
- **THEN** the timer uses the configured delay and a chord can cancel feedback

#### Scenario: Cancel target selection

- **WHEN** the player cancels an active target modifier
- **THEN** the filter clears without selecting the nearest unit
