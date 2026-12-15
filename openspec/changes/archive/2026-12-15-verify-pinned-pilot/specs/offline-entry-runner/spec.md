## ADDED Requirements

### Requirement: Pinned two-client verification
The maintainer verifier SHALL support an explicit comparison with the local Era and Forever Blizzard UI sources and leave standalone verification isolated from local settings.

#### Scenario: Missing or invalid pin
- **WHEN** source verification is requested with either checkout missing, incomplete, modified or mismatched
- **THEN** fail before running addon tests without fetching a replacement

#### Scenario: Required provider absent
- **WHEN** a required scenario, offline block, clean control or isolated fault lacks providers on a selected client
- **THEN** withhold the pinned pass even if the standalone scenarios succeed

#### Scenario: Extracted toolkit
- **WHEN** CI runs the packaged pilot with both source trees
- **THEN** check both commit IDs and provider counts and retain the report separately from the standalone run
- **AND** leave all required live observations unresolved
