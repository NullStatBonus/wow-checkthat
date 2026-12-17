## MODIFIED Requirements

### Requirement: Guard a focused start
The /ct focus command SHALL verify the client, loaded addon version, plan digest and category selection before starting a run.
#### Scenario: Stale handoff
- **WHEN** a binding differs or an open run still has pending or unverified checks
- **THEN** no run starts and existing progress remains
#### Scenario: Correct selection
- **WHEN** every binding matches
- **THEN** the selected categories run with the imported plan digest and previous picker preferences remain
#### Scenario: Complete but editable
- **WHEN** the selected cards have results and a new focus command matches
- **THEN** the new run can start without closing the previous run and the previous results remain available
