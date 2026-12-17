## ADDED Requirements

### Requirement: Client refresh regression checks

The harness SHALL keep the hook manifest aligned with the bundled client builds and preserve earlier offline levels. Historical calibration SHALL supply the original scene conditions without adding optional panels to the current census.

#### Scenario: Signatures remain unchanged across builds
- **WHEN** a refreshed client declares the same prohibited hooks
- **THEN** the manifest identifies the new build and level 9 rejects those hooks

#### Scenario: Replay optional or archived scenes
- **WHEN** a test needs a load-on-demand panel or a historical scene outside focused play
- **THEN** the test supplies the missing setup locally and still checks the results
- **AND** later tests see the original client surface

### Requirement: XML slider value bounds

Level 9 SHALL apply numeric slider minimum and maximum attributes from templates and inline elements before attachment. An omitted bound SHALL retain the inherited value.

#### Scenario: A derived slider changes only the minimum
- **WHEN** a slider inherits a range from -1 to 50 and sets its minimum to 0
- **THEN** its range is 0 to 50

#### Scenario: A stock speaker slider attaches
- **WHEN** the voice template declares bounds of 0 and 100 and the fixture has output volume 36
- **THEN** the attached slider reads 36 and displays 36 percent
