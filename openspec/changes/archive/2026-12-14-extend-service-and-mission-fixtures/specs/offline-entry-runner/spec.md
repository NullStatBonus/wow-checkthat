## ADDED Requirements

### Requirement: Client service fixture isolation
Level 9 SHALL keep export requests in memory and scope supplied sort keys to their locale and collation strength.

#### Scenario: Busy export
- **WHEN** a second save request arrives during an active export
- **THEN** the query reports that an export is already in progress and preserves the original request

#### Scenario: Completion received twice
- **WHEN** two identical completed snapshots follow a single export request
- **THEN** the listening addon receives one result without any file writes

#### Scenario: Locale context changes
- **WHEN** a Forever locale context changes its locale
- **THEN** subsequent sort key queries use the new locale and requested strength
