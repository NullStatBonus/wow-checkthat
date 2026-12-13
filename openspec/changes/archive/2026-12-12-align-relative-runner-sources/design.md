## Context
The loader folds relative file names when a dependency root is present.

## Goals / Non-Goals
Identify the same addon from a relative or absolute TOC. Leave loading and rule matching unchanged.

## Decisions
Use the same path helper for event handlers, nil reads and API call sources from level 8 onward.

## Risks / Trade-offs
Direct runner users can now see previously omitted diagnostics. Earlier levels keep literal paths.
