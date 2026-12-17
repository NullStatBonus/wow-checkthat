## ADDED Requirements

### Requirement: Focused chat capture feedback
CTProbe SHALL report missing public chat kinds for the current build during focused play. It SHALL exclude its own feedback and consume each event and line at most once in the same frame. Diagnostics SHALL omit message text and player names.

#### Scenario: Missing chat output
- **WHEN** a public event has no matching first-window line in its frame
- **THEN** the probe reports that kind once per watch and leaves the reading pending

#### Scenario: Separate messages in one frame
- **WHEN** a repeated say line and a new system line arrive in one frame
- **THEN** only the system line supplies the new system observation

#### Scenario: Unavailable listener
- **WHEN** chat hook setup or event registration fails
- **THEN** the probe reports the failure and retries setup on the next play command
