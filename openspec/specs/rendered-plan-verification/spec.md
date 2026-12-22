# rendered-plan-verification Specification

## Purpose
Observe the bound UI of a running addon scenario in a local browser and identify insufficient evidence without granting a native result.

## Requirements

### Requirement: Bind browser outcomes to real addon observations
Explicit verification SHALL reconcile required rendered assertions against the corresponding observed addon checks on each requested client. Missing or ambiguous proof SHALL block success without granting in-game credit.

#### Scenario: One clipped label
- **WHEN** Lua reports the expected text but Chromium clips the label
- **THEN** the text check fails and the report identifies the check and client
- **AND** visible pixels alone cannot satisfy the text check

#### Scenario: Incomplete card inventory
- **WHEN** a compiled card applies to the requested client but its result is missing or duplicated
- **THEN** verification blocks success in both the report and JUnit output

#### Scenario: Inputs change during the handoff
- **WHEN** a declared dependency or shared source changes between flow replay and the final control
- **OR** an on-demand sibling changes after loading or requested media changes after observation
- **THEN** verification SHALL withhold a passing report

#### Scenario: Repeated button dispatch
- **WHEN** a test already clicked the reviewed target or the verified action dispatches a nested button click
- **THEN** verification SHALL reject the action even when the expected state is visible

#### Scenario: Compare native panel observations
- **WHEN** a maintainer supplies a saved calibration batch and two panel screenshots
- **THEN** the comparison SHALL preserve repeated clicks, isolate the panel and report differences between the game, harness and browser
- **AND** missing click positions or a mismatched reference build SHALL prevent a complete match
- **AND** a click match SHALL NOT grant native visual approval

#### Scenario: Covered input
- **WHEN** the browser and fresh harness disagree on the event target
- **THEN** the action fails without a direct fallback

#### Scenario: Overlapping windows change order
- **WHEN** an equal-level parent rises above a peer in the same stratum and returns below it
- **THEN** static and live playback SHALL place the opaque controls and their children in the simulator's focus order
- **AND** center clicks SHALL reach the visible receiver while explicit strata, levels and region sublevels remain effective
- **AND** widget identities SHALL stay stable and unchanged consecutive captures SHALL share a scene

#### Scenario: Anchored scroll child
- **WHEN** a scroll child fills its viewport by anchors without an explicit size
- **THEN** capture SHALL preserve the resolved child dimensions and apply scroll offsets and ancestor clipping

### Requirement: Protect visual evidence
The comparison path SHALL keep references read-only. Approval SHALL require complete evidence and explicit consent.

#### Scenario: Incomplete capture
- **WHEN** a required observation is missing or incomplete
- **THEN** explicit verification exits nonzero and approval leaves references unchanged
