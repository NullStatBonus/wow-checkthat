## ADDED Requirements

### Requirement: Bind a live pilot comparison to a clean Git tree
The candidate checker SHALL run fresh offline and live verification from the committed tree and emit only a sanitized success summary with the tree, versions, plan digest, client builds and counts.

#### Scenario: Matching open attempt
- **WHEN** a required step matches only in an open run
- **THEN** the command emits no verified summary

#### Scenario: Candidate changes during verification
- **WHEN** the checkout becomes dirty or its tree changes before the comparison finishes
- **THEN** the command refuses the claim

#### Scenario: Previous report present
- **WHEN** an earlier report exists but the verifier produces no new result
- **THEN** the command refuses the claim
