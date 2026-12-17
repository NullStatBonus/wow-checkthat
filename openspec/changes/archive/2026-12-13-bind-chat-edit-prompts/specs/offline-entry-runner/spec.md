## ADDED Requirements

### Requirement: Voice transcription window initialization
On both clients level 9 SHALL bind the named chat prompt before the Blizzard voice script initializes and route registered events through the chat frame with matching source.

#### Scenario: Voice mute status changes
- **WHEN** speak for me is active and the runner delivers a mute change
- **THEN** the voice window updates the prompt and disables activation while muted
- **AND** unmuting restores the speech prompt and activation
