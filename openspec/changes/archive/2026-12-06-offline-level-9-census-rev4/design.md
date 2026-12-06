## Context

Level 8 gives default answers where level 7 left a stub, but each default is a chosen value and nothing keeps state: a setter changes nothing, a character has no gear, bags or group, and `C_*` calls that read client state answer nothing. The release bar for 1.3.0 is that every API name used by 3 or more addon families (`tools/corpus_scan.py`, 92 pinned repositories) answers from a model or from measured data on both clients.

## Decisions

- **One new level, opt-in.** All of it is level 9 (AGENTS.md, Compatibility). `tests/test_level8_golden.lua` pins level 8 to `main`. `ct test` runs the newest level as before; a test keeps an older one with `{ level = 7 }` or `{ level = 8 }`.
- **State models first.** Character, `C_*` and widget state own the calls they answer. Recorded and measured data fill only where a model answers nothing, only nils or an empty list. A measured value replaces only a typed default, a census stub or a chosen "answers nothing". A mock always wins.
- **Typed defaults are marked.** A documented function that nothing models answers 0, `false`, `""` or nil by its documented types, and the answered-nothing report keeps it, marked `(typed default)`, so a developer still sees what is not modeled.
- **One binding state, one cursor.** The binding family answers from one binding state; `ctx.moveCursor` and `ctx.character({ input = ... })` move the same cursor, and the mouse focus follows it.
- **Blizzard's Lua only from the developer's disk.** `CT_UI_SOURCE_ERA` and `CT_UI_SOURCE_FOREVER` name a local copy; nothing is copied or shipped, and without them the fake client answers as before. `make test` ignores them.
- **Census rev 4 is additive.** `objTypes` holds only frames whose metatable type differs from their kind; a reader of rev 3 ignores it.
- **CTProbe collects in parts.** A whole collect is at most 10 parts on Forever and 5 on Era, each ended by a reload, so a part stays under the client's limits. It never calls a function that exports the tester's loadout.

## Risks

- Chosen values can still disagree with the game; `docs/contracts.md` lists each with its basis.
- `tools/clients/templates.json` grew from 1.9 MB to 2.8 MB, and level 9 runs are about 10% slower.
- Measured font sizes and SimpleHTML heights win over the model formulas.
- In-game checks are owed before the tag (PR #421): census rev 4 on each client, `/ctp values` in parts on Forever, and `/ctp collect` stop and restart.

## Non-Goals

- #403: Fake client: dropdown, slider and chat edit box behaviour beyond the level 9 data models.
- #414: Measure the chosen level 9 answers: base stats, defense, tooltip anchor and padding.
- #417: Offline level 9: run the tests with the Blizzard UI source configured, and load DropdownButton.lua.
- #418: Level 9: measure the macro icon picker order, console commands and trait export string.
- #419: Level 9: harvest scrapping eligibility and item bind types.
- #420: frame-fields.json: regenerate Era nodes that came from Wrath, Cata, Mists and TBC folders.
- #423: Script budget misses work in code the JIT compiled before the budgeted call.
