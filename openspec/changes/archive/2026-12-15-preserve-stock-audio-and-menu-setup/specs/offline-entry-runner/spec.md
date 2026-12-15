## ADDED Requirements

### Requirement: Stock combat audio settings
The level 9 harness SHALL preserve available Blizzard audio providers and callback metadata.

#### Scenario: Settings change
- **WHEN** a combat audio setting changes on either pinned client
- **THEN** its stock callback retains the registered refresh and preview behavior

#### Scenario: Custom pulse sounds
- **WHEN** a Forever addon substitutes a pulse sound in the public map or through the stock setter
- **THEN** the stock getter reads the substitution and the setter refreshes the active manager
