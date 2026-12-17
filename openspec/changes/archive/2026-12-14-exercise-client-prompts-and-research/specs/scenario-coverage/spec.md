## ADDED Requirements

### Requirement: Distinct encounter warnings and chat messages

The event observer SHALL count chat and encounter warnings separately through addon callbacks.

#### Scenario: A targeted boss warning

- **WHEN** the test supplies a boss chat line with the target, duration and sound flag
- **THEN** the addon can read the chat line and receive the four-field warning
