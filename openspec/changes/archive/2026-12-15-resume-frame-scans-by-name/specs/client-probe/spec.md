## ADDED Requirements

### Requirement: Resume frame scans by name

W13 SHALL resume by the names already observed for the current build and character key. A partial import SHALL preserve an earlier finished scan and its source build for that key.

#### Scenario: The UI changes across reloads
- **WHEN** a frame disappears and new frame names sort before the previous position
- **THEN** the next part reads the new names and omits the vanished frame from the finished map

#### Scenario: The frame list cannot be read
- **WHEN** enumeration fails
- **THEN** the probe keeps previous readings and reports no success
