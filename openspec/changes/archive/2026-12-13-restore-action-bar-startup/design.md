## Context

Captured bars lacked inherited guards. Era could also request an anchor before the first layout existed.

## Goals / Non-Goals

Match initial visibility and size. Leave full layout emulation outside this fix.

## Decisions

Reuse existing Edit Mode methods and the existing Era positioning fallback. Supply no synthetic layout.

## Risks / Trade-offs

Tests which need visible bars must show them explicitly.
