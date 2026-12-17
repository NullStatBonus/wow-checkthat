## Context

Two client snapshots and their UI trees supply signatures and source contracts. Some registrations iterate tables. Literal registration scanning missed four events in the pinned Forever tree.

## Goals / Non-Goals

Model observable behavior and preserve provenance. Native camera rendering (#643), private aura rendering and vehicle controls (#747), virtualized view internals (#702), unimplemented event effects and nested gamepad handlers (#746) remain outside this change. Track residual inventory in #547.

## Decisions

- Read the routing tables selected by Camelot startup. Preserve documented payloads. Treat other registrations as unknown payloads.
- Require explicit event startup in a fixture so ordinary tests retain their subscription set. Check dispatcher targets against the matching client files, including nil arguments.
- Keep the existing scroll provider lifecycle. Copy working vector types into edge fades and advance interpolation with the fixture clock.
- Prefer client implementations where they operate on active state. Preserve the distinction between empty callbacks, unimplemented handlers and modeled calls.

## Risks / Trade-offs

Source shape can change. The routing test checks each handler against the configured source and guards against cross-track leakage. Widget state does not verify pixel output.
