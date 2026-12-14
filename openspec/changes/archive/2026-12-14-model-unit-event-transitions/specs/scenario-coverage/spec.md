## ADDED Requirements
### Requirement: Player callback attribution
The event probe SHALL observe player changes through state and actions and distinguish local money feedback from incoming lines.

#### Scenario: Change an action in place
- **WHEN** a spell in the same slot becomes unusable
- **THEN** the listener attributes the usability callback to the state change

#### Scenario: Observe a player death
- **WHEN** the probe enables the Era death filter and enters the dead state
- **THEN** the listener records both combat log callbacks with no positional arguments
