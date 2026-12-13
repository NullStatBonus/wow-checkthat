## ADDED Requirements

### Requirement: Attribute optional offline blocks
Verification SHALL check each client path against the target TOC before replay and execute the block with the selected interface, logical addon name and default addon-test API. It SHALL require passing checks, matching simulator build and client, and HIGH block confidence. Block measurements SHALL contribute to approximation and provenance gates.

#### Scenario: Swapped client
- **WHEN** a Forever path selects an Era-only TOC or another addon
- **THEN** verification rejects the plan before running it

#### Scenario: Shared client TOC
- **WHEN** a TOC lists both interfaces
- **THEN** each requested client uses its matching interface and an unqualified standalone run retains its default

#### Scenario: Passing check with approximate answer
- **WHEN** a block passes its assertions using a nearest measured template
- **THEN** verification fails offline and the report counts the approximation without exposing its arguments

#### Scenario: Stale answer
- **WHEN** only the block uses an answer from a different build
- **THEN** that client cannot pass live verification
