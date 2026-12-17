## ADDED Requirements
### Requirement: Replay fixed Lua helper probes
Candidate verification SHALL replay the fixed M6, M7 and M8 readers and compare the retained results against both clients' measurements.
#### Scenario: Large whole number
- **WHEN** Forever groups one trillion
- **THEN** the result has four thousands separators and no integer overflow
#### Scenario: Missing table item
- **WHEN** the probe looks up a missing item with tIndexOf
- **THEN** Era returns no values and Forever returns one nil value
#### Scenario: Missing group
- **WHEN** a client lacks the recorded format or helper or number group
- **THEN** the verifier withholds live credit for that client
