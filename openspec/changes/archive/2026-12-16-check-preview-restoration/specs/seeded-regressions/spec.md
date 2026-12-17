## ADDED Requirements

### Requirement: Restore settings after temporary test mode

The seeded suite SHALL detect lost settings when a run resumes or another addon takes over on either client.

#### Scenario: Resume with a saved false value
- **WHEN** a run enables preview, reloads and ends
- **THEN** preview returns to false and the backup is cleared
- **AND** treating false as an absent backup fails the restoration check

#### Scenario: Replace with an unrelated run
- **WHEN** a different addon starts a run during preview
- **THEN** the old addon restores its setting and clears the backup
- **AND** restoring only on a normal end fails the replacement check
