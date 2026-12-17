## ADDED Requirements

### Requirement: Observe gameplay workflows on request

CTProbe SHALL collect bounded gameplay observations only after explicit opt-in. It SHALL identify the client build, retain evidence separately from calibration, share the passive event listener and stop at reload. It SHALL NOT request services, automate input or store identifying arguments. The reader SHALL distinguish direct team results from independent display observations, unsupported data and other builds.

#### Scenario: No gameplay opportunity

- **WHEN** the player starts collection out of combat outside an instance and reloads without entering a match
- **THEN** an idle reading may exist but no final result is inferred and the listener remains off after loading

#### Scenario: Unequal display and legacy score

- **WHEN** Arathi widgets show different totals while a legacy query returns zeroes
- **THEN** the report preserves the conflicting readings together without changing simulator confidence

#### Scenario: Natural callback

- **WHEN** an eligible reward or trade event occurs
- **THEN** the probe retains only bounded counts and signatures with protected fields masked, without saving names, item links or amounts

#### Scenario: Unavailable sample

- **WHEN** a reader is unavailable, encounters combat or receives opaque input
- **THEN** collection cannot infer a successful result or expose a protected value

#### Scenario: Mismatched build

- **WHEN** the requested build has no matching observations
- **THEN** comparison cannot substitute a different build or the passive event totals
