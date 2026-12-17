## ADDED Requirements

### Requirement: Inspect the provider inside an addon hook
Level 9 hooks SHALL expose `ctx.uiSourceInstalled(name)` for the current load's exact Blizzard Lua installation record.

#### Scenario: Reload a client with local source
- **WHEN** a helper comes from local Blizzard Lua before and after a reload
- **THEN** each load reports true for that helper

#### Scenario: Use packaged providers
- **WHEN** the source is missing or disabled
- **THEN** the check returns false even if a fallback answers the call
