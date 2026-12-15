## ADDED Requirements

### Requirement: Author-visible measurement provenance
The test command SHALL report attributed measurement counts by client, API, method and source-build status when auditing confidence. It SHALL offer an independent current-measurement gate.

#### Scenario: Stale or approximate answer
- **WHEN** an addon uses a nearest answer or a measurement without a matching build and the author requests current measurements
- **THEN** fail the gate and identify the client and API without including measurement inputs or return values

#### Scenario: No attributed answers
- **WHEN** a test uses only explicit mocks or no measured templates
- **THEN** the gate permits the run and reports no measurement credit

#### Scenario: Calls through helpers
- **WHEN** a recognized client helper uses a measurement with a visible addon caller
- **THEN** include that answer and exclude calls attributed to test code or runner setup

#### Scenario: Recorded sound mismatch
- **WHEN** an addon plays the checkbox kit on SFX then repeats it without a channel in the same frame with the first handle active
- **THEN** report PlaySound as a chosen default and withhold high confidence
