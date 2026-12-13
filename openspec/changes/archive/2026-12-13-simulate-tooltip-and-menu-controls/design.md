## Context

The fake client has measured widget behavior and structured tooltip data. The configured UI can capture its own processor registry. Packaged mixin methods may also be missing when the global tooltip is created.

## Goals / Non-Goals

Make lookup, display, callbacks and reuse testable in both modes. Leave native taint and secret data, complete XML restoration, rendered pixels and unverified marching border insets under #547, #645, #715 and #736.

## Decisions

Keep measured widget methods. Share one callback registry for direct and structured data paths. Rebind installed mixin methods on the global tooltip after late loading. Retain the frame access checks when forwarding to data getters. Use controlled time and inspect pooled regions for stale state.

## Risks / Trade-offs

The simulated protection check covers available frame restrictions and combat. It cannot establish native permission for a live action. Tooltip labels depend on cached data. Source and packaged tests share adapters for unavailable native behavior.
