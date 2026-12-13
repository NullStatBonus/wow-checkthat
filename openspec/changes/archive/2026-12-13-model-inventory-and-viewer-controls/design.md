## Context

Stage 2 (#547) compares both families against their local UI scripts. Forever shares most cooldown viewer methods across several mixins.

## Goals / Non-Goals

Use verified inheritance and client-specific state transitions. Rendering, protected input, private bag setup, full XML registration and unresolved combined damage and hit chance setters remain under #547, #644, #701 and #747.

## Decisions

Keep empty viewer hooks classified as defaults. Test direct command calls without extending the plan allow list. Keep family-specific speech help formats. Reject missing inventory types after comparing the same invalid call with Camelot UI Lua.

## Risks / Trade-offs

Direct calls isolate private globals and can only verify dispatch where the destination remains a stub. The friends comparison samples one client and a small set of callbacks.
