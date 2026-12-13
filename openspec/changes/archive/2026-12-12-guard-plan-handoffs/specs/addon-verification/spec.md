## ADDED Requirements
### Requirement: Verify plan handoff
Addon verification SHALL reject inconsistent version checks and ambiguous verdict checklists before simulation.
#### Scenario: Alternatives on a card
- **WHEN** a purpose-tagged plan presents different verdicts as separate Expect checkboxes
- **THEN** strict validation identifies the step and requests one visual decision
#### Scenario: Unexpected version
- **WHEN** the first step requires an exact addon version different from the target
- **THEN** verification rejects it before replay
#### Scenario: Manual override
- **WHEN** the player passes an automatic step manually
- **THEN** strict evidence cannot count the result as automatic
### Requirement: Show completed background checks
An open tracker SHALL refresh when background checks settle without a foreground result.
#### Scenario: Hidden card
- **WHEN** a background check passes behind a hidden manual card
- **THEN** the expanded step and category counts update while the card remains hidden and focus stays unchanged

### Requirement: Bind evidence to compiled plan bytes
The verifier SHALL derive the same plan digest as the compiler, including inferred revision requirements.
#### Scenario: Background step without explicit revision
- **WHEN** compilation infers revision 5
- **THEN** the matching saved run is current for that plan and revision 1 imports remain unchanged
