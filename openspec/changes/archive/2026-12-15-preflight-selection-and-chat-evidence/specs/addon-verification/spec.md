## ADDED Requirements

### Requirement: Selection and chat preflight
The calibration preview SHALL reject incompatible selection results for the same recorded inputs and incomplete public chat structures before replay.

#### Scenario: Two friendly targets
- **WHEN** equal recorded inputs on one build yield different selection colors
- **THEN** preview reports a U6 mismatch without disclosing character names

#### Scenario: Distinct reaction directions
- **WHEN** two readings differ in their recorded target-to-player reactions
- **THEN** the verifier checks the observations independently

#### Scenario: Placeholder public chat
- **WHEN** a public sender line lacks the masked layout or player link
- **THEN** preview reports missing evidence
