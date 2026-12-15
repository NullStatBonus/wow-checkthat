## ADDED Requirements

### Requirement: Reviewed request confidence ceiling
Level 9 SHALL limit confidence to PARTIAL or lower when addon code calls a reviewed request-only provider for that client. It SHALL preserve caller filtering and unsupported-call diagnostics.

#### Scenario: Addon requests rated information
- **WHEN** an addon calls RequestRatedInfo and the test confirms the request
- **THEN** the assertion passes and the HIGH gate fails on both clients

#### Scenario: Test setup requests information
- **WHEN** only test setup calls the request provider
- **THEN** that request does not lower addon confidence
