## ADDED Requirements
### Requirement: Separate channel choice and immediate repeats
The C8 reader SHALL retain its existing mixed-channel calls and capture delayed pairs using the same kit, first without a channel argument and then with SFX. It SHALL preserve false results and distinguish zero returns.

#### Scenario: Combat begins during the delay
- **WHEN** the next pair would run in combat
- **THEN** the reader skips remaining playback and marks the controls interrupted

#### Scenario: No previous controls
- **WHEN** the offline replay reads an earlier C8 capture
- **THEN** it checks the original fields and retains the known mismatch without calibration credit
