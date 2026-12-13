## Context

Source-backed choice layout bypassed the public widget handler. An empty callback also received different credit depending on whether it came from a module or the harness.

## Goals / Non-Goals

Use the live widget handler and distinguish empty callbacks from implementations. Cover shared chat, unit and merchant state. Full chat tab layout, heal prediction, merchant list rendering, extended confirmation and native speech remain outside this change (#547, #716, #747, #570, #609, #652).

## Decisions

Restrict choice definitions to common options and use a private dialog table during load. Skip narration startup. Apply the existing empty-body check after stub and recording detection, including for untagged callbacks (#741). Compare the previous checkout under the same counting rule.

## Risks / Trade-offs

Source installation can mask fixture state. Check both profiles, including replacement callbacks and negative cases. Historical coverage counts include empty functions and need recalculation before comparison.
