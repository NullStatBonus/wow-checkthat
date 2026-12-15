## Context
The game saves the failed check's fact hit in the final attempt. Visual clipping may occur even when the position measurement passes.

## Goals
Preserve the failing value and isolate it from unrelated facts, notes, character names and later log entries.

## Decisions
Check exact run identity, version, plan digest, client build and outcome position. Accept one numeric last-value hit. Rebuild the fact from validated parts and use the existing Lua assertion evaluator. Parse isolated fixtures as data. Keep the original digest and refuse existing output folders.

## Risks
A number itself can be sensitive. Authors must choose and review a safe value. A reproduced rule failure cannot establish the cause or prove an addon fix.

## Non-Goals
Rendering judgments and multi-observation comparisons remain part of broader evidence review under #496.
