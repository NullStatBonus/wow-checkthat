## ADDED Requirements

### Requirement: Timed instance prompts and pooled control state

Level 9 SHALL support optional boot and pending lock timers in character lockouts and preserve logical selection on supported pooled controls.

#### Scenario: Expire a pending lock

- **WHEN** an enforced lock reaches its deadline without a reply
- **THEN** the dialog closes without accepting or declining and saved instances remain unchanged

#### Scenario: Reply before expiry

- **WHEN** a player declines an active lock and a second response follows
- **THEN** the first response remains recorded and the pending timer returns zero

#### Scenario: Reuse a popup

- **WHEN** a dialog with boss tooltip scripts hides
- **THEN** the pooled text region releases its hover handlers

#### Scenario: Follow a nested control

- **WHEN** Forever navigation scrolls a row into a different pooled frame
- **THEN** selection follows the corresponding child in the replacement row
