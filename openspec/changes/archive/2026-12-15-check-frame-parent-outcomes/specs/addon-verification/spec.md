## ADDED Requirements

### Requirement: Validate every frame parent outcome
W13 preflight and calibration replay SHALL require exactly one outcome per named frame. The outcome SHALL be a nonempty parent name or a true root, anonymous parent or parent error flag.

#### Scenario: A complete scan omits one parent result
- **WHEN** a frame retains its type but loses its only parent outcome and the frame count still matches
- **THEN** verification and replay reject the scan
