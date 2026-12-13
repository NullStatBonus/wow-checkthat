## Context

Stage 2 (#547) compares packaged behavior to the UI source for both clients. Some Era callbacks refer to absent UI objects or look up a map after detaching.

## Goals / Non-Goals

Exercise explicit events, marker ownership, filtering, coordinates and lifecycle errors. Server selection of a unique vignette, native drawing, missing Era dependencies, additional world quest providers and tooltip paths remain outside this batch (#547, #644, #701, #747).

## Decisions

Use the base map handlers when a pin inherits them. Keep GUID and pin lists aligned on removal. Preserve the Era provider cleanup errors. Use local implementations for Era quest initialization, pin creation and numbering when required UI objects are missing. Separate map IDs from fog IDs. Validate fixture types and reject conflicting fog definitions.

## Risks / Trade-offs

Local UI scripts share some state with the harness. A passing comparison cannot prove the native client's rendering or server results. Era vignette tests supply the missing namespace. Several tests provide explicit map and tooltip objects.
