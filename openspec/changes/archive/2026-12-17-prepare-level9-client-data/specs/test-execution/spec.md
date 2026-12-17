## ADDED Requirements

### Requirement: Isolated level 9 client preparation
The runner SHALL reuse verified client data within large level 9 batches when LuaJIT supports serialization and SHALL keep mutable state private to each run.

#### Scenario: Batch with serialization
- **WHEN** more than two waves of level 9 files run with string.buffer
- **THEN** each worker receives fresh data for the project root with widget aliases intact
- **AND** a failed round trip fails the run

#### Scenario: Independent client sources
- **WHEN** a test uses an alternate root or runs without serialization
- **THEN** the harness reads the selected JSON source directly
