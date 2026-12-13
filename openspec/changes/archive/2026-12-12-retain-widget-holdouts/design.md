## Context
Both saved probes have the same four widget outcomes. The Forever simulator build differs from the captured build.

## Goals / Non-Goals
Detect changed callbacks and values with independent samples. Keep live evidence requirements intact. Programmatic input cannot prove physical mouse behavior or visible layout.

## Decisions
Store only build, interface, completion and the four fixed probe fields. Run the packaged test under the extracted toolkit and compare its output against the checkout fixtures. Require the packaged probe and pilot to agree on simulator build. Keep strict behavior comparison separate from historical regression checking.

## Risks / Trade-offs
An intentional widget change can require a new sample. A historical match never supplies a live run or a current probe. The archive check runs one extra test process per client.
