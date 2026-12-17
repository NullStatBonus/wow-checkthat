## Context

Both level 9 clients used empty functions for two panel initialization scripts. The source snapshots agree on startup behavior.

## Goals / Non-Goals

Match the reviewed load behavior for panel buttons and scroll frames. Visible clipping remains a player judgment under #496.

## Decisions

Remove the empty functions so the Blizzard UI models run. Prefer XML child keys, falling back to globally named children. Initialize the scrollbar before user input. Keep earlier simulator levels unchanged.

## Risks / Trade-offs

Templates depend on child creation order. Exercise the real template and reinitialize it through the legacy child name.
