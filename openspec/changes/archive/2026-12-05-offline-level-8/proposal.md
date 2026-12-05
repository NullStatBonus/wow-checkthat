## Why

A survey of 46 installed addons (2026-12-05) loaded only 8 offline at level 7: addons need their dependencies, their XML frames, Blizzard's templates and Lua helpers, and believable answers for the character and the client. Without them a developer must mock most of the client before a test passes its load step (#367, #368, #370, #371, #374, #361).

## What Changes

- **Typed widgets (#367):** every documented widget method answers its documented type; one metatable per widget type with a method table; unknown keys read nil; `GetChildren`/`GetRegions`; protected frames anchor to frames out of combat.
- **Dependencies and TOC (#368):** dependencies load first from sibling folders; TOC variables and inline conditions; sibling paths; missing files skipped with a warning.
- **Default answers (#370, #361):** the character, place, screen, CVars, secret values, `C_AddOns`, addon messages (`ctx.addonSent`), Settings API, item colours and names, `C_EncodingUtil`, file checks.
- **Blizzard's Lua helpers (#371):** `tests/fake_blizzard.lua`, own code that behaves as Blizzard's source.
- **Templates and XML (#374):** Blizzard's virtual templates (`tools/clients/templates.json`), addon XML frames, inline handlers and `<Script>` bodies.
- `ct test` runs level 8; `ct.test` option `level` keeps a test at 7; `ct.API` 2. Contract: offline 8, ctx 2.

## Capabilities

### Modified Capabilities

- `offline-entry-runner`: the level requirement; six added requirements for level 8.

## Impact

`tests/harness.lua`, new `tests/fake_*.lua`, `tools/entry_runner.lua`, `tools/addon_test.lua`, `tools/ct.py`, two maintainer tools and their data files in `tools/clients/`, docs. Level 7 and below keep their answers (AGENTS.md, Compatibility). No CheckThat/ change.

## Non-Goals

- Recording the remaining client data in game (#369 census, #373 bulk recordings): separate changes.
- XML layout (`<Anchors>`, `<Size>`), rendering, a real ScrollBox. The remaining gaps the survey found are #377.
