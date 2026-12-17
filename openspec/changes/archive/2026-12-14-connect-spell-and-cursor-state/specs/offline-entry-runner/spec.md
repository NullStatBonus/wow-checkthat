## ADDED Requirements
### Requirement: Queue and targeting identity
Level 9 SHALL distinguish a queued player spell from a running one and keep the same targeting GUID through placement.

#### Scenario: Cancel a queued spell
- **WHEN** the addon cancels a queued ID during a cast
- **THEN** only the running spell remains current

#### Scenario: Place a targeting spell
- **WHEN** the fixture places an active ground target
- **THEN** the reticle clears and the sent event identifies the same cast

### Requirement: Item confirmation and client actions
The harness SHALL resolve refundable mail confirmations against the held item and provide supported unit and action answers from local state.

#### Scenario: Remove an item during confirmation
- **WHEN** the cursor no longer holds the pending item
- **THEN** acceptance leaves the mail slot empty and preserves refund eligibility

#### Scenario: Release a Forever action
- **WHEN** the addon releases a populated action slot
- **THEN** the action history includes the resolved slot and supplied unit and button

#### Scenario: Cancel Era tracking
- **WHEN** a tracking buff is cleared
- **THEN** the tracking texture and spell clear and listeners receive the update
