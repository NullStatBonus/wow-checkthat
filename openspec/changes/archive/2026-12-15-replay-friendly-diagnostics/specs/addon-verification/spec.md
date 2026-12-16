## ADDED Requirements

### Requirement: Independent friendly selection diagnostics

A private U6 preview SHALL replay every available friendly NPC diagnostic from the selected build independently of the original observations and SHALL preserve failures from either source.

#### Scenario: A later selection differs

- **WHEN** the original reading matches and a current repeat differs from the simulated selection
- **THEN** the preview fails and reports the reverse reaction and selection type without revealing the character profile

#### Scenario: Only older diagnostics exist

- **WHEN** no matching build has a friendly diagnostic
- **THEN** the original U6 result stands without substitution from prior builds
