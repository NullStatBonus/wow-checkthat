## Context
The loaded source report identifies shared native dependencies. Stock Lua continues to own UI decisions.

## Goals / Non-Goals
Model observable state and record requests. Native permissions, protected input, media playback and network activity stay outside the simulation.

## Decisions
Store progress by movie ID. Keep opening cinematic state independent. Map explicit social GUIDs to accounts. Resolve buffs by filtered index before checking cancellation. Use the selected form for all getters. Reuse the item request list.

## Risks / Trade-offs
Source signatures do not prove native timing or restrictions. Fixture choices control availability. Duplicate toy names resolve deterministically to the lowest usable owned ID.
