## ADDED Requirements

### Requirement: Era incoming snapshot notifications
Level 9 SHALL support separate incoming account currency and auction replication notices on Era without adding the Forever service APIs.

#### Scenario: Repeated notices
- **WHEN** a test supplies the same Era notice twice
- **THEN** registered listeners receive two callbacks without arguments and legacy list state stays unchanged
