## ADDED Requirements

### Requirement: Model preview icon requests
Level 9 SHALL retain the latest ReplaceIconTexture file ID or path per preview on both clients.

#### Scenario: Preview reuse
- **WHEN** two models share a source and one replaces its icon
- **THEN** only that preview carries the requested asset and selecting or clearing its source resets the request
