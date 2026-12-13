## ADDED Requirements

### Requirement: Deliver explicit cast outcomes

At level 9 the character model SHALL accept a separate castResult transition for a stored non-channel cast. It SHALL deliver only the chosen outcome with the original IDs, then stop the cast. An ordinary clear SHALL retain its previous stop-only behavior.

#### Scenario: Interrupt a cast
- **WHEN** a test supplies an interrupted outcome and interrupter GUID
- **THEN** the listener receives interruption with the GUID before the optional bar ID and no success or failure

#### Scenario: A stale result arrives
- **WHEN** the supplied cast ID differs from the stored ID
- **THEN** the transition fails without changing the cast or firing an outcome
