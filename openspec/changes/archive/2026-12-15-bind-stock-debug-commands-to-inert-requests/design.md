## Context
Both clients expose the two slash handlers and guard them before handling user text.

## Goals
Exercise those guards without evaluating user text.

## Decisions
Bind private dependencies to the loaded handlers. Reuse the script recorder and raw data path lookup. Store the path only. Clear transient requests on reload.

## Risks
A replacement global must never receive text for execution. Tests cover replacement functions, function expressions and metatable lookups.

## Non-Goals
Frame picking and inspector rendering remain outside offline coverage under #547. No plan receives additional commands.
