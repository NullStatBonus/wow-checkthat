## ADDED Requirements

### Requirement: Snapshot event provenance
The report SHALL distinguish Era incoming snapshot notices from Forever currency and auction requests.

#### Scenario: Different request surfaces
- **WHEN** both clients exercise the account currency and auction replication listeners
- **THEN** only Era gives these callbacks inbound-only attribution
