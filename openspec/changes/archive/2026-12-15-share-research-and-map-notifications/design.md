## Context
The Era action button refreshes after research closure. Vanilla UIParent reads the follower type.
## Goals
Test consumers without exposing absent producers.
## Decisions
Reuse the survey validator. Keep the research selection and map methods on Forever.
## Risks
Open state is explicit. Native timing remains unmeasured.
## Non-Goals
Activating panels or enabling missing services is outside the event inventory (#545).
