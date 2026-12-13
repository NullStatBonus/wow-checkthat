## Context
The client mixes shared methods into individual controls. A receiver needs its own predicates, selection, event subscriptions and cached values.

## Goals / Non-Goals
Exercise shared state and callback boundaries. Live font metrics and map rendering (#697), audio and full viewer tooltips (#631, #702), and remaining settings startup behavior (#623) stay outside this change.

## Decisions
Reuse settings factories and delay mirrored control registration until first data access. Share the panel's state between configured and packaged controls. Use intrinsic scripts for newly created message frames. Retain the existing map singleton. Reuse viewer methods only where source identity and matching providers permit it (#750).

## Risks / Trade-offs
Older totem fixtures keep their five-result contract. Real-time audio and rendering are outside the fake clock. Era's map handler removal error follows the checked source.
