## Context

Generated documentation describes secret operations and frame flags. UI callers show how helpers compose.

## Goals / Non-Goals

Keep level 8 unchanged. Native taint, rendering, hardware input and service transactions remain outside this batch (#635 through #638).

## Decisions

Use a private weak-key map for wrapped inputs, bitwise union for forbidden flags and existing abbreviation rules for number formatting.

## Risks / Trade-offs

Lua tables approximate native secret values. Locale rules, frame ordering and native timing need independent evidence.
