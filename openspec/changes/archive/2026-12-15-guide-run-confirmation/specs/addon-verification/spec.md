## ADDED Requirements

### Requirement: Confirm run completion before collection

A handoff for an open run SHALL identify the in-game route to the original character and tell the player to confirm closure and wait for the chat acknowledgement before reloading.

#### Scenario: The original character is unknown

- **WHEN** a completed open run awaits collection
- **THEN** the guide points to Past runs and Open run without printing a character name
- **AND** it requests confirmation before saving without asking to repeat the checks
