## Context

Stage 2 inventory #547 exposed high-use hook targets that did nothing in the packaged simulator. The local UI source also registers panels in a private environment.

## Goals / Non-Goals

Cover single-panel state, selection, bag ownership and blocked actions under #627. Full panel layout, native rendering, input and XML startup remain outside this batch. Broader container and gossip behavior remains tracked in #703 and #713.

## Decisions

Use frame visibility for bags, a shared layout registry and the active panel delegate for slot queries. Preserve the measured left anchor. Use source callbacks when available except where missing XML setup breaks behavior. Install nested callbacks before sharing the panel registry. Resolve implicit quest objective queries by stored selection and explicit indices by visible row.

## Risks / Trade-offs

Opening a panel cannot establish native layout or working item buttons. Keep unsupported callbacks visible in inventory and exercise state transitions on both clients. Scope the visibility changes to level 9.
