## ADDED Requirements

### Requirement: Social and action controls dispatch current choices

Level 9 SHALL model supported action bar, gossip, friends and dialog controls for Classic Era and Forever while preserving loaded UI handlers.

#### Scenario: Show a confirmation directly

- **WHEN** a script shows a generic confirmation before any wrapper call and clicks accept
- **THEN** the dialog uses the supplied label and calls the supplied callback

#### Scenario: Retry a channel invitation

- **WHEN** Enter fails to join a channel and a later attempt succeeds
- **THEN** the first attempt keeps the dialog open and only the successful attempt records membership

#### Scenario: Choose how to leave settings

- **WHEN** the user chooses apply and exit on the discard prompt
- **THEN** the panel commits before exiting
