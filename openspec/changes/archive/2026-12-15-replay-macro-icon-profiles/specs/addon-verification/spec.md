## ADDED Requirements

### Requirement: Full macro icon profiles
Level 9 SHALL replay every complete C2 profile in picker order. Optional Forever profiles SHALL preserve existing entries in the destination table and the default catalog.

#### Scenario: Smaller profile has a wrong order
- **WHEN** two adjacent icons are swapped only in the shorter complete profile
- **THEN** calibration fails even if the larger profile matches
