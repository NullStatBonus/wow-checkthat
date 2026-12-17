## ADDED Requirements

### Requirement: Stock Forever aura group assignment
With the Forever group factories loaded, the custom aura container SHALL use Blizzard's group manager to assign frames to fixture auras. Without the factories it SHALL retain standalone assignment.

#### Scenario: An aura moves up after a removal
- **WHEN** two auras have frames and the first aura disappears
- **THEN** the remaining aura retains its frame and Blizzard's manager releases the other frame to the simulator pool

#### Scenario: Aura group code uses a private helper
- **WHEN** the pinned script resolves a public fixture instance ID
- **THEN** the public ID remains unchanged and the helper stays outside addon globals
