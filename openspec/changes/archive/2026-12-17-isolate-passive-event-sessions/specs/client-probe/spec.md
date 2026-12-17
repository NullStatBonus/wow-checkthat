## ADDED Requirements

### Requirement: Isolate passive listening windows

CTProbe SHALL retain the latest opt-in window per build independently of cumulative event counts. The window SHALL report registration results, signature counts, counts of related stock events and sample drops. It SHALL omit argument values and player information.

#### Scenario: A second run is quiet
- **WHEN** a player stops and restarts the listener and only a related stock event occurs
- **THEN** the session report shows that count and no fresh target sample, even if the cumulative report has a prior match

#### Scenario: Registration fails
- **WHEN** the client rejects a listener while accepting others
- **THEN** the session report distinguishes that rejection from an accepted listener with no recorded calls

#### Scenario: Incomplete or incompatible evidence
- **WHEN** a window has only related events, dropped samples or rejected registrations
- **THEN** the session comparison cannot pass and never credits a native trigger

#### Scenario: No matching window
- **WHEN** a player supplies only cumulative data or another build's session
- **THEN** the session comparison rejects the input without substituting older results
