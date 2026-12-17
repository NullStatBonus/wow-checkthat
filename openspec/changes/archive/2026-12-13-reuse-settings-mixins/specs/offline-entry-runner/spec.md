## ADDED Requirements

### Requirement: Verified settings control methods

The level 9 source loader SHALL reuse the validated settings scripts for the nameplate tutorial, raid preview and arachnophobia checkbox mixins on both clients.

#### Scenario: A preview is created after settings load

- **WHEN** the settings registration order and origins match the client and a raid preview is created
- **THEN** the preview binds its compact frame to the player

#### Scenario: A method has a different owner

- **WHEN** another file defines a method or an existing provider owns it
- **THEN** the loader preserves the current method

#### Scenario: Settings registration order is invalid

- **WHEN** two callbacks come from one script in place of two expected scripts
- **THEN** the loader leaves the settings control mixins unchanged
