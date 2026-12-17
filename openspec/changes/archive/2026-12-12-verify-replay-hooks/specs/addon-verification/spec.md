## ADDED Requirements

### Requirement: Verify replay results per client
The verifier SHALL support explicit trusted Lua hooks for full and focused replays and require a final passing attempt for each selected step on each applicable client.

#### Scenario: Hook prints a pass
- **WHEN** a hook prints a pass but the run records a partial
- **THEN** verification fails and writes no new focused guide

#### Scenario: Manual override
- **WHEN** a player press supplied by a hook passes an automatic check
- **THEN** verification rejects the override

#### Scenario: Different client results
- **WHEN** one simulator passes and another skips an applicable check
- **THEN** the successful client cannot establish coverage for both
