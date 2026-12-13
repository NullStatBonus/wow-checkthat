## Context
The source loader wraps callback registry functions to initialize tables on first use. Late mixins can take these wrappers directly.

## Goals / Non-Goals
Keep source identity checks for both clients. General inference from method names and unverified providers stays outside this change (#547).

## Decisions
Map each wrapper to its exact function only during inspection. Normalize parent and child before comparing them. Preserve all existing source location, build, provider, hook and child override checks.

## Risks / Trade-offs
A newly wrapped function without an origin remains uncredited. Generated manifests must be reproducible against both local checkouts.
