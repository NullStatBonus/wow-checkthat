## ADDED Requirements

### Requirement: Service callback attribution
Catalog coverage SHALL distinguish incoming service state from callbacks caused by addon requests on the same client.

#### Scenario: Era multi-stack cancellation
- **WHEN** the listener observes a multi-stack post, one completed stack and cancellation
- **THEN** the start and progress callbacks identify the post and the failure callback identifies cancellation

#### Scenario: Forever instance vote
- **WHEN** the harness starts a vote, submits a response and advances through expiry
- **THEN** the listener attributes the start, update and finish to those respective actions
