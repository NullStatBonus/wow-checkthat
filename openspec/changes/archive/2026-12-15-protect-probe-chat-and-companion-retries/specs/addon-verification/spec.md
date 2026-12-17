## ADDED Requirements

### Requirement: Safe chat and companion collection
CTProbe SHALL preserve player drafts and distinguish a disabled load-on-demand companion from an unknown loader failure.

#### Scenario: Disabled companion
- **WHEN** the focused companion load returns DISABLED
- **THEN** chat identifies CTProbeLoD and asks the player to enable it for the character while H5 stays incomplete

#### Scenario: Draft changes
- **WHEN** the chat box cannot be verified as empty and focused or a hook replaces the inserted link
- **THEN** the probe leaves the draft untouched and records no successful insertion
