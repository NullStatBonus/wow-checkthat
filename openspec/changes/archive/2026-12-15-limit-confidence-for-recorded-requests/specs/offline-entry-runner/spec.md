## ADDED Requirements

### Requirement: Confidence for recorded outbound requests
Level 9 SHALL put addon calls that record channel silence, quest pin overlap, specialization removal, survey, support or Discord authorization, refresh and lobby requests in chosenDefaults by API name only.

#### Scenario: Addon verifies an outbound request
- **WHEN** the addon records these requests and the scenario passes
- **THEN** confidence cannot exceed PARTIAL and a HIGH gate fails without disclosing request arguments

#### Scenario: Test setup records a request
- **WHEN** only test code calls the request provider
- **THEN** that request does not lower addon confidence
