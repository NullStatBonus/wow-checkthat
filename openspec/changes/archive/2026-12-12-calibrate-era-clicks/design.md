## Context

Era 1.15.9.71313 and Forever 1.60.1.71346 agree on programmatic clicks.

## Goals / Non-Goals

Match the recorded order. Physical input stays outside this probe.

## Decisions

Use the existing level 9 switch. Keep older levels unchanged.

## Risks / Trade-offs

A callback may mutate state before OnClick. Verify order on both clients and compare the saved Era trace.
