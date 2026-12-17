## ADDED Requirements

### Requirement: Check packaged calibration and handoff contents
The toolkit gate SHALL check the extracted pilot against the checkout's build provenance, confidence evidence and required cards on both clients. The distributed harness SHALL include its provider inventory.

#### Scenario: Internally consistent stale pilot
- **WHEN** a pilot and its seeds agree on a different build from the current checkout
- **THEN** validation fails even if both claim HIGH confidence

#### Scenario: Incomplete player guide
- **WHEN** the guide digest matches but a focus command, required card mode or scenario link differs
- **THEN** validation fails

#### Scenario: Local overrides
- **WHEN** developer settings supply external UI source, census paths or Lua startup code
- **THEN** the packaged pilot and widget tests run independently of those overrides
