## ADDED Requirements

### Requirement: Button dispatch and native evidence
The level 9 runner SHALL distinguish handled click phases from verified native outcomes.

#### Scenario: Button remapped
- **WHEN** a press resolves a different button from the unit disposition
- **THEN** the runner resolves the unit again before invoking a supported callback

#### Scenario: Native action
- **WHEN** addon code submits a macro action to the offline click handler
- **THEN** the handler reports the selected phase without executing the macro and the call lowers confidence

### Requirement: Tracking controls and template evidence
Level 9 SHALL preserve requested region layers and identify unsupported spell data and client-specific controls.

#### Scenario: Unknown categories
- **WHEN** addon code reads spell diminishing returns without a fixture
- **THEN** the fallback limits confidence on either client

#### Scenario: Forever tracking
- **WHEN** a Forever fixture supplies categories and timer updates
- **THEN** the status tray follows the fixture and releases expired items while Era exposes only the shared native API

#### Scenario: Region layer
- **WHEN** an addon creates a texture, line or mask with a layer and sublevel
- **THEN** its initial draw layer and sublevel match those arguments

#### Scenario: Recorded template rejection
- **WHEN** the probe reproduces the forbidden template error on a different build
- **THEN** it identifies the observation build and classifies the result as modeled
