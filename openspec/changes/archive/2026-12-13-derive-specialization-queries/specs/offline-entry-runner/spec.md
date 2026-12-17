## ADDED Requirements

### Requirement: Specialization lookups from active and captured data

Level 9 SHALL distinguish specialization IDs from tab indices and use the client's role enumeration.

#### Scenario: Replacing talent tabs

- **WHEN** a fixture replaces a tab with the same ID and a new name and role
- **THEN** queries by ID use the replacement and role enum queries by index follow the current tab

#### Scenario: Captured fallback

- **WHEN** the active tabs lack an ID
- **THEN** the model may use a matching ID from the current client build's specialization returns and shall not expose a redacted name or infer an enum for NONE
