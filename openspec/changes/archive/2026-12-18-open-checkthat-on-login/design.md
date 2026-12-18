# Design

## Context

An incomplete checklist can resume on load. A completed checklist can remain available for review and retry until the player ends the run. Counting only the presence of a saved run conflates these states.

## Goals / Non-Goals

Protect quiet startup with completed results on both clients. Retain existing behavior for unresolved work. Decisions about deliberately hidden cards, background-only checks, previously viewed screens and the independent Categories window stay in #1010.

## Decisions

Use the level 3 lifecycle runner to load each TOC with the real addon and saved state. Exercise the existing sample plan with selected categories. Verify the same run survives, the card and resume message appear together for an unfinished step, and both stay quiet after completion. Check the old builds separately, outside the repository.

## Risks / Trade-offs

Startup tests simulate login. They cannot verify window placement in the live client. Only synthetic fixtures enter source control.
