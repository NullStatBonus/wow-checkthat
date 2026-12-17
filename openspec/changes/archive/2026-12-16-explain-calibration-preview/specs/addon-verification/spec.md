## ADDED Requirements

### Requirement: Explain unresolved batch calibration groups

The batch preview SHALL report unresolved groups by reason without including private profile names or granting verification credit.

#### Scenario: Partial scene collection
- **WHEN** the current selection sample includes only a friendly scene
- **THEN** the diagnostic lists the remaining required scenes for that client

#### Scenario: Comparison failure
- **WHEN** a complete group fails replay and has no successful static fallback
- **THEN** the diagnostic distinguishes the failure from an absent current sample
