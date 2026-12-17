## ADDED Requirements

### Requirement: Social queries and offer state
Level 9 SHALL resolve trade, achievement, ping and mentorship queries using the client surface and configured state.

#### Scenario: A trade offer changes
- **WHEN** an offered bag slot holds a different item at acceptance
- **THEN** the simulator removes the stale offer without accepting or transferring the replacement

#### Scenario: A comparison is cleared
- **WHEN** the selected unit is cleared before its inspection response
- **THEN** no ready event is delivered for that request

#### Scenario: A ping setting is disabled
- **WHEN** the realm supports pings and the user disables them
- **THEN** the realm query remains enabled and a macro ping reports the settings error

#### Scenario: A tooltip requests a unit aura
- **WHEN** an indexed tooltip receives a unit, index and filter
- **THEN** the selected aura supplies the tooltip text and an absent aura supplies no lines
