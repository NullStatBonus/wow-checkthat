## ADDED Requirements
### Requirement: Replay item queries
Level 9 candidate verification SHALL check I19 range answers, I20 item links and U9 GUID lookup results on each client.
#### Scenario: Recorded link with empty fields
- **WHEN** an addon requests an item whose recorded link has blank character fields
- **THEN** the simulator supplies the client link format with the simulated level and preserves explicit fixture links
#### Scenario: Unmeasured range input
- **WHEN** the range query returns the fallback answer for an input outside I19
- **THEN** confidence reporting identifies the chosen default
