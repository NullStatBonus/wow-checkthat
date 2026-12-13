## Context

The XML specifies different callback order for scroll and resize. Era can supply a source frame registry while the scrollbar still uses the packaged registry.

## Goals / Non-Goals

Preserve control events and map state on both clients. Live input, rendering and timing remain outside this change (#503, #531, #701, #547).

## Decisions

Use native widget types for event frames. Keep the intrinsic callback in widget state so replacing the addon script preserves the control. Load source templates when available and supply matching definitions for packaged runs. Initialize the missing callback table on mixed Era scrollbars. Apply the map controller to the stock container while retaining its measured initial scale.

## Risks / Trade-offs

The simulator dispatches changed sizes and offsets synchronously. Scope this to intrinsic controls. Keep earlier XML levels unchanged. Stock map fallback zoom remains available without art layers.
