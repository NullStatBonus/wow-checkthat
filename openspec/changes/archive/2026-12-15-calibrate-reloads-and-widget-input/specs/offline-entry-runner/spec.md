## ADDED Requirements

### Requirement: Preserve saved data by addon at Level 9
The runner SHALL restore dependency and load-on-demand saved variables once per owner after its files and before its ADDON_LOADED handler.

#### Scenario: A dependency updates its loaded counter
- **WHEN** the dependency updates its saved counter and a dependent addon loads
- **THEN** dependent files and handlers observe the same updated value

#### Scenario: An optional addon stays closed across a reload
- **WHEN** the optional addon loads again after an intervening session
- **THEN** the prior saved data remains available to its owner and per-character data stays isolated

### Requirement: Match measured Level 9 input widget structure
The runner SHALL expose the measured region order and draw layers for the panel button and input box templates and preserve natural text width during wrapping.

#### Scenario: Template supplies an intrinsic child
- **WHEN** the template installs a region under a placeholder key
- **THEN** the replaced placeholder does not contribute a child frame
