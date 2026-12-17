## ADDED Requirements

### Requirement: Binding profiles and player spell callbacks
Candidate verification SHALL replay C5, M11, M12, S8, S11, U6, U7 and U8 on matching builds for both clients. It SHALL preserve explicit binding inputs and check successful casts from inside the callback.

#### Scenario: Successful player cast
- **WHEN** the replay receives a successful player spell event
- **THEN** the callback receives four arguments and the completed cast has zero casting information results

#### Scenario: Target observations distributed across sessions
- **WHEN** each recorded scene is available across multiple sessions on one build
- **THEN** the verifier accepts the combined scene inventory and the replay checks every observation

#### Scenario: Learned player spell in Forever
- **WHEN** the fixture places Attack in the first player book slot
- **THEN** the query returns slot one and player bank zero
