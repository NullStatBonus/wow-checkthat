## Context

Stage 2 (#547) checks the active client inventory. The shared classes file defines talent defaults that Forever replaces at the end of Blizzard_Tutorials.toc.

## Goals / Non-Goals

Preserve queue order, client overrides, class identity, console history and editing behavior. Full edit mode startup, rendered tips and colors, profession gear selection and native clipboard effects remain outside this change (#547, #644, #701, #747).

## Decisions

Use the same class root for talent and profession tutorials. Keep empty hooks callable and classify them as defaults. Exercise direct new player experience registration separately from automatic tutorial selection. Leave the bag completion listener active after an item lock. Route commands to the restricted fake console. Reuse settings pools during edits.

## Risks / Trade-offs

Fixture objects stand in for UI children and display methods. Private Blizzard environments can hold different globals from packaged controls. Verify both configurations and inspect game-specific overrides.
