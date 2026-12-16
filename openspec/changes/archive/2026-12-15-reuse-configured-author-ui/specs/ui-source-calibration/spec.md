## ADDED Requirements

### Requirement: Reuse author UI configuration
Author preparation SHALL verify the selected configured checkout and use its resolved path for the provider probe.

#### Scenario: External addon has a configured client
- **WHEN** the addon directory supplies a valid client folder through its environment configuration
- **THEN** preparation verifies that client and checks providers without downloading a second checkout

#### Scenario: Configured path fails verification
- **WHEN** a nonempty client path is missing or invalid
- **THEN** preparation stops before provider probing or downloading another tree
