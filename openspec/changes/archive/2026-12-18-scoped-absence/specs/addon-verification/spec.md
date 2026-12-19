# Spec Delta

## ADDED Requirements

### Requirement: Attribute declared fallback checks

The verifier SHALL recognize an expected missing global only for a declared client and scenario when client or dependency evidence supports its absence and an addon read precedes a required fallback check. Raw nil reads SHALL remain visible.

#### Scenario: Fallback verified

- **WHEN** the matching client lacks the known global, the addon reads it and the required fallback assertion passes
- **THEN** that read can support the scenario and the matching plan's offline block
- **AND** an unrelated unexplained read still limits confidence

#### Scenario: Evidence missing

- **WHEN** a declaration is unknown, the provider is installed, the client supplies the global or the fallback is untested
- **THEN** the declaration cannot raise confidence or validate a control

#### Scenario: Older manifests

- **WHEN** the scenario contains only a list or checks and events
- **THEN** existing validation and attribution are unchanged
