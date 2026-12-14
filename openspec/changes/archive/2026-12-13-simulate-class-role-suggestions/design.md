## Context

UnitRoleDocumentation describes an optional tuple. The stock unit menu checks visibility and suggestions separately.

## Goals / Non-Goals

Exercise both menu branches with scenario inputs. No assumptions about live class balance or policy.

## Decisions

Resolve the existing unit record and look up its class. Reuse listing role flag order. Keep queue choices and assignments independent.

## Risks / Trade-offs

Missing class rows return no values. Tests needing a specific result must supply class data.
