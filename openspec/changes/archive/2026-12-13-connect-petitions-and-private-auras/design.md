## Context
The source loader runs selected files from installed client trees. Native operations still need scenario data.

## Goals / Non-Goals
Reuse stock callbacks and current fixtures. Registrar transactions and server responses remain outside #818. Dungeon role data stays in #821.

## Decisions
Select only the shared tooltip Lua file on Forever. Read the questgiver selection independently of the quest log. Keep petition edits local to the current copy.

## Risks / Trade-offs
Source order may drift. Check actual tooltip routing and stock controls. These simulations cannot confirm server acceptance.
