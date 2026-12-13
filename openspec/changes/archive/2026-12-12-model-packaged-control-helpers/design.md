## Context

Packaged runs need control behavior even without local UI source. Source files can retain load-time placeholders or separate copies of shared registries.

## Goals / Non-Goals

Cover top-level helpers and their observable state for #741 and #623. Broader inventory and client fidelity remain tracked in #547. Exclude native rendering, protected dispatch, binding persistence, hardware and untested nested definitions.

## Decisions

Use the callback registry for sliders and lists. Share settings and menu state with source-backed callers. Resolve the table removal alias at runtime. Use named point removal and preserve both offsets. Run input setup once per style and dispatch priority subscribers first.

## Risks / Trade-offs

The packaged list has a 200-row cap. Source-backed and packaged tests cover observable results without asserting identical frame allocation. Inventory counts describe implementations and cannot certify native fidelity.
