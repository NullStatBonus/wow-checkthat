## Context
Vanilla loads the shared queue updater. Role checks also serve battlegrounds. Choice state can serve scenarios.

## Goals / Non-Goals
Defer only exclusive finder paths. Keep shared state and availability probes active.

## Decisions
Use exact API names and existing build-matched feature checks. Keep raid and dungeon gates independent.

## Risks / Trade-offs
Future captures can change the result. Missing evidence restores the choices to active scope.
