## Context
A passing offline test can coexist with incomplete, stale or contradictory client results.
## Goals / Non-Goals
Verify both clients with explicit inputs. #496 covers generating guided cards and feeding observations back into tests. #494 needs independent measurements.
## Decisions
Run the existing tests once per addon, compute predictions and coverage from those results and replay the plan. Use the seeded corpus directly. Publish only names, counts, build identifiers and verdicts. An offline CI run can pass without claiming live verification.
## Risks / Trade-offs
A missing probe or differing build blocks the combined claim. Instrument only measured-value answers. A measured template cannot establish full API behavior.
