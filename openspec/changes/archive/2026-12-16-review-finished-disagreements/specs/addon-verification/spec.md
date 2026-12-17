## ADDED Requirements

### Requirement: Review conflicting finished evidence before requesting another run

The guide SHALL withhold a new focus request that repeats a disputed finished pass on the simulator or probe build. Independent categories SHALL remain eligible. Review advice SHALL grant no release credit.

#### Scenario: Disputed setup
- **WHEN** a finished pass and a partial disagree on a step that supplies a captured value
- **THEN** the guide requests review and excludes both the provider category and its dependent categories from new focus commands

#### Scenario: Prior version passed
- **WHEN** only an older addon version passed and the current version still needs a check
- **THEN** the older pass does not prevent a new focus request
