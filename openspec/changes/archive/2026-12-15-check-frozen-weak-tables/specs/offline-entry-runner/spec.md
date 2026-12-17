## MODIFIED Requirements

### Requirement: Track frozen table identity and snapshot changes
Level 9 SHALL recognize a marked table by identity and report changes to its metatable or surviving shallow contents at clean checks. The freeze operation SHALL retain its defaulted classification.

#### Scenario: Repeated freeze after overwrite
- **WHEN** an addon replaces an existing field and freezes the same table again
- **THEN** the clean check detects the change against the original snapshot

#### Scenario: Delegated assignment
- **WHEN** a preexisting new-index handler forwards a write to a different table
- **THEN** the original table stays clean

#### Scenario: Weak entries
- **WHEN** collection removes an unreferenced weak entry from a frozen table
- **THEN** the snapshot allows its collection and the clean check passes
- **AND** replacing a retained entry still fails the check
