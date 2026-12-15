## ADDED Requirements

### Requirement: Empty override attribution and service callback evidence
The inventory SHALL separate verified empty stock overrides from models and record service delivery through addon observations.

#### Scenario: Empty Classic override
- **WHEN** the installed empty method matches its pinned declaration and documented reason
- **THEN** the inventory attributes the method to a client hook without model credit

#### Scenario: Artifact callback labels
- **WHEN** the probe advances loaded artifact history
- **THEN** the listener observes completion and update under the action that advanced history
