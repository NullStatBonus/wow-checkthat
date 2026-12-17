## ADDED Requirements

### Requirement: Captured settings callbacks
With matching source and registration order, level 9 SHALL populate the captured non-Mac settings callback slots without invoking them during load.

#### Scenario: Explicit registration
- **WHEN** a test invokes the slots in order
- **THEN** stock action bar settings use the public override table and nameplate stacking updates the live CVar
- **AND** the registrar continues to call new registrants immediately

#### Scenario: Callback source mismatch
- **WHEN** two files supply the expected number of callbacks but both callbacks originate from one file
- **THEN** the loader preserves the original slots
