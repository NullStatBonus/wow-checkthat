## ADDED Requirements

### Requirement: Explicit spectator observations and legacy player form
Level 9 SHALL use explicit spectator snapshots on both clients and the existing player aura preference for the Era legacy form query. Matched requests and reads on these paths SHALL report chosen behavior.

#### Scenario: Spectator target remains stable
- **WHEN** a spectator requests another target or leaves
- **THEN** only request intent changes, target reads stay detached and reload clears intent

#### Scenario: Missing spectator state
- **WHEN** a request lacks the required spectator state
- **THEN** Era retains empty reporting and Forever retains default reporting without activating a mode

#### Scenario: Legacy form read
- **WHEN** an Era player and target have different explicit form preferences
- **THEN** WantsAlteredForm() reads the player and the global stays absent on Forever
