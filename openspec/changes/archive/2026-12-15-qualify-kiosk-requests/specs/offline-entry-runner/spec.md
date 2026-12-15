## ADDED Requirements

### Requirement: Qualified kiosk request evidence
Level 9 SHALL record supported kiosk requests as chosen only within explicitly enabled session fixtures and leave service outcomes unchanged.

#### Scenario: Forever requests god mode
- **WHEN** an enabled Forever session receives a zero-argument EnableGodMode call
- **THEN** the session records the request without changing player abilities and replacing the account clears the flag

#### Scenario: Era starts a session
- **WHEN** an enabled Era session receives a zero-argument StartSession call
- **THEN** the harness records chosen intent and leaves Forever-only methods absent
