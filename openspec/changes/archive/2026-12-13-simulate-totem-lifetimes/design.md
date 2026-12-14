## Context

TotemFrame checks dismissal before right click. CooldownViewerItemData uses start plus duration for expiration and tracks modRate separately.

## Goals / Non-Goals

Keep timers, targets and events consistent with the current slot. Live timing and native targeting restrictions remain unverified under #547.

## Decisions

Use the duration object for remaining time and a virtual timer for expiry. Verify record identity before removal. Keep slot capacity and multicast choices intact. Cache the selected unit by totem identity and clear stale target and focus references on removal.

## Risks / Trade-offs

Untimed fixtures do not expire. Simulated slot order and timing may differ from live event delivery.
