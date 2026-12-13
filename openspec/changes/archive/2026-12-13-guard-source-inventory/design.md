## Context
The coverage probe already separates confirmed hooks from other empty bodies.

## Goals / Non-Goals
Show unresolved work without granting behavior credit. Do not infer hook intent from a name or an empty body.

## Decisions
Derive work counts from active gaps. Compare the existing source probes with the same rank rules as the packaged inventory. Require confirmed hooks to retain their classification.

## Risks / Trade-offs
A reclassification requires source review. The guard cannot detect a behavior change that leaves the classification unchanged.
