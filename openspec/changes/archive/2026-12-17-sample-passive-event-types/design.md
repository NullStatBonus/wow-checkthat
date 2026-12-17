## Decisions

Store signatures by version and build on the two supported clients. Limit each group to 16 distinct signatures and each callback to eight arguments. Reuse a single private frame and end registration on stop or reload. Compare whole signatures and ignore injected notifications.

## Non-Goals

No values, action automation, automatic upload, new release credit or inference from an event that never appeared. Native confirmation remains open in #875.
