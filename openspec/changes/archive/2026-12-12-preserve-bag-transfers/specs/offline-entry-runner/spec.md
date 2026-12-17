## ADDED Requirements

### Requirement: Conserve inventory during automatic bag placement

At level 9 the simulator SHALL move an entire picked-up stack to a free destination, notify each affected bag once and reject stale cursor operations.

#### Scenario: An addon watches a cross-bag transfer
- **WHEN** a picked-up stack goes to another bag with a free slot
- **THEN** both bag listeners see the source empty and the destination holding the original stack

#### Scenario: An operation loses its source
- **WHEN** the source item ID changes before placement or the cursor changes before queued deletion
- **THEN** the stale operation leaves inventory and the current cursor unchanged
