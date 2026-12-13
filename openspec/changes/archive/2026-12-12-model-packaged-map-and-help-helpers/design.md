## Context

The inventory in #547 exposed gaps in high-use tables (#741, #701). Copied UI functions can retain empty placeholders, and late-loaded source functions can be wrapped in a nonempty error handler.

## Goals / Non-Goals

Implement observable state and test both modes. Leave native rendering, secure dispatch, autonomous map collisions, transition playback and hardware input for client evidence. Other helper families remain under #741.

## Decisions

Use the supplied map ancestry and quest data. Preserve client-specific task rules and distinct minimap index and ID setters. Bind callbacks to the same frames, tooltip state and registries that addons read. Use the unit frame source adapter for native method delegates.

Read the LuaJIT opcode of the original function when it has a single instruction. Compare with a function that returns no values in the running LuaJIT build. Count a verified client extension point as present on a working table while reporting its direct call as empty. Keep placeholders and unverified defaults visible as partial coverage. Apply the same classification to merge-base inventories.

## Risks / Trade-offs

A nonempty function can still be wrong. This check only detects an empty body. Changes to source loader wrappers require calibration. Review coverage changes using the same probe on both revisions. Existing 200-row layout limits apply.
