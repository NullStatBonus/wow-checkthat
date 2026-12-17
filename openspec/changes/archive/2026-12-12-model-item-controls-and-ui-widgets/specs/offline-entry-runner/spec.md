## ADDED Requirements

### Requirement: Item changes, binding contexts, maps and optional UI sources

Level 9 SHALL use shared fixture state for supported item, action and map calls and respect client restrictions in UI source manifests.

#### Scenario: Socket cancellation
- **WHEN** a socket proposal closes before confirmation
- **THEN** the proposed gem remains in inventory

#### Scenario: Binding context
- **WHEN** an active context overrides a default key
- **THEN** the active binding takes precedence

#### Scenario: Map selection
- **WHEN** a fixture supplies different map metadata for two maps
- **THEN** queries resolve the requested map

#### Scenario: Inapplicable cooldown viewer
- **WHEN** the manifest excludes the active game type
- **THEN** the loader skips its files
