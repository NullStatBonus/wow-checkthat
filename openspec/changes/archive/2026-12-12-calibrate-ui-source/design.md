# Design
## Context
#502, #503 and #504 track aura, widget and utility discrepancies from source-backed runs.
## Goals / Non-Goals
Keep source-backed and default behavior under test. Client measurements remain separate under #494.
## Decisions
Resolve client-family utility files in TOC order so they extend the shared environment. Respect provider injection and preserve port behavior without source. Check explicit measured fixtures separately from source implementations.
## Risks / Trade-offs
Source code may require XML children or load-time class state. Reproduce dependencies with minimal fixtures and check both configured source trees.
