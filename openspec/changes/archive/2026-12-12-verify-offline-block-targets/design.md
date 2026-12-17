## Context

A shared TOC listed Era first. Both client runs returned interface 11509. The legacy offline API also lacked ActiveRun when the RowCheck handler ran.

## Goals / Non-Goals

Attribute results to the actual client and target, use the same confidence rules and protect the default standalone offline path. The separate audit of fixed chosen defaults is #530.

## Decisions

Resolve both client TOCs before replay. Pass trusted addon identity and interface from the selected TOC as runner arguments. Keep these options outside imported plan data. Use the real CheckThat API during verification. For an explicit standalone client, choose the corresponding number in a multi-interface TOC. Keep the original unqualified default.

Apply the existing confidence evaluator to the block. Combine its counters with the test counters on a copy. Expose counts and names without arguments or error stacks. Keep block results out of the scenario counts.

## Risks / Trade-offs

An older offline level may lack a simulator build. Standalone execution remains available. A release claim requires a known build. A different client in the first TOC position cannot supply evidence for a requested second client.
