## ADDED Requirements

### Requirement: Verify author UI source per client
The installed author tools SHALL verify the selected pinned build and detect actual Blizzard Lua providers before reporting availability.

#### Scenario: Mixed providers
- **WHEN** an author requests a source helper and a harness function
- **THEN** preparation reports their separate providers and the client environment setting

#### Scenario: No source providers
- **WHEN** the selected checkout passes Git checks but the harness finds no Blizzard Lua providers
- **THEN** preparation fails and the author skill labels fallback checks as packaged only
