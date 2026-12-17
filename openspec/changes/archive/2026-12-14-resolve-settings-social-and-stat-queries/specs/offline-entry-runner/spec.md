## ADDED Requirements

### Requirement: Verified settings and social helpers
Level 9 SHALL reuse pinned settings and Battle.net helpers when the source and generated slots match.

#### Scenario: Reuse the graphics initializer
- **WHEN** an addon requests a quality section with two settings
- **THEN** the source initializer retains the settings and computes their extent without repeating registration

#### Scenario: Resolve a game identity
- **WHEN** an Era friend has multiple games and one matches the given GUID
- **THEN** the legacy query returns the matching game and parent account IDs

#### Scenario: Record a role request
- **WHEN** a connected Forever player confirms an invite request to an online game account
- **THEN** the local request retains the game ID and three role choices

### Requirement: Forever combat samples
Level 9 SHALL resolve ranged power, spell critical chance and glancing values from exact samples and honor unit stat restrictions.

#### Scenario: Default weapon skill
- **WHEN** a glancing query omits weapon skill
- **THEN** the lookup uses the configured main hand skill with the supplied defense skill
