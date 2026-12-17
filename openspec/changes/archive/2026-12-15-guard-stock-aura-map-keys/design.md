## Context
Blizzard_AuraContainerGroups.lua creates empty maps and marks them DisallowSecretKeys before assigning aura frames.

## Goals
Detect invalid lookups and assignments at the stock call site without changing addon tables.

## Decisions
Scope the guard to the pinned Lua file. Use the existing tracking call and add lookup and assignment handlers only on empty marked tables without metatables.

## Risks
Lua handlers miss raw operations and keys already present. Keep the general API defaulted and preserve the explicit retained-key audit.

## Non-Goals
General table security and Era behavior remain under #864.
