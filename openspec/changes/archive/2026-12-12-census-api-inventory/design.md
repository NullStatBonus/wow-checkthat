## Context

Usage covers a subset of the client census.

## Goals / Non-Goals

Count named functions and table paths separately. Runtime verification stays with #497.

## Decisions

Append unused names after the existing probe list to preserve lazy frame behavior. Count widget method names once. Preserve all table paths including numeric keys. Leave usage blank when the scanner cannot count individual table methods.

## Risks / Trade-offs

Coverage depends on the selected build and UI source. Repeated method names need individual receiver tests.
