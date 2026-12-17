## ADDED Requirements
### Requirement: Service action attribution
Event scenarios SHALL attribute mail, account, trade, guild, duel, group, stable, arena, widget, color, screenshot and played-time callbacks to their triggering actions.

#### Scenario: Mail outcomes
- **WHEN** a test collects money, attempts an invalid send and closes the mailbox
- **THEN** the listener attributes success, failure and close to separate actions
