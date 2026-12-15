## ADDED Requirements

### Requirement: Premade search delivery and nested tutorial attribution
Coverage SHALL exercise premade searches independently of dungeon queues and verify nested stock tutorial hooks before attribution.

#### Scenario: Browse without a dungeon finder
- **WHEN** a premade search fails, retries successfully and reports a listing
- **THEN** the probe observes failure, results and listing update separately

#### Scenario: Class callback has no instructions
- **WHEN** a reviewed nested tutorial callback matches its pinned declaration and empty body
- **THEN** coverage classifies it as an intentional client hook
