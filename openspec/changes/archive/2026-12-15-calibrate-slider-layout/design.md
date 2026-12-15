## Context
The XML reader omitted orientation and the thumb layer. OptionsSliderTemplate inherits its orientation.

## Goals
Use both pinned definitions and keep the plain slider default.

## Decisions
Apply orientation in template order with local layout attributes last. Read the captured settings tuples without changing the global category counter.

## Risks
The replay covers three slider templates. Other templates inherit the same XML behavior.

## Non-Goals
Pixel rendering stays outside this offline check (#494).
