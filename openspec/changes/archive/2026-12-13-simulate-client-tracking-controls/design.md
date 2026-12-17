## Context
A handled press does not establish a native action outcome. Missing category data can look like a valid empty list.

## Goals / Non-Goals
Exercise client-specific state and preserve confidence boundaries. Native action outcomes (#700), rendering (#643, #715), and live spell restrictions (#547) require separate evidence.

## Decisions
Use the same press and release rules for both clients. Resolve unit remaps before dispatch. Invoke addon callbacks in an insecure context and restore it on error. Never run macro text or snippets. Attribute unseeded category reads at the public API boundary. Keep shared fixtures independent of Forever UI. Classify an observed rejection as measured only on its matching build.

## Risks / Trade-offs
Tray layout and animation remain approximations. A different build can change template access. The test runner checks the exception text and retains the observation build.
