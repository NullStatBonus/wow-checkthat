## Context

Level 7 makes every client function exist; most answer nothing, frame methods return a chainable stub, and an addon loads alone. The survey showed what real addons trip on first: numeric getters, `getmetatable(f).__index`, dependencies and sibling TOC paths, TOC conditions, Blizzard's helpers (`CreateFont`, pools, CallbackRegistry), the Settings API, CVars, HereBeDragons' map data, `C_EncodingUtil`, template children and XML frames.

## Decisions

- **One new level, opt-in.** All of it is level 8 (AGENTS.md, Compatibility: a changed answer can change a test's result). `ct test` runs the newest level as it always has; a test keeps 7 with `{ level = 7 }`.
- **Data from Blizzard's source, code our own.** Return types and templates are generated from wow-ui-source by two maintainer tools into `tools/clients/`; the helpers are compact re-implementations that cite their source files. No Blizzard code is copied or run.
- **Defaults only replace stubs.** `H.level8` installs a default only where the client has the name and level 7 left a stub (`st.generated`), so a model or a mock always wins and the answered-nothing report (#372) shrinks to what is really missing.
- **An idle character in a capital.** Chosen values (`docs/contracts.md`) favour code paths that run at login: alone, in Stormwind City, out of combat, default settings.
- **Shared metatable per widget type.** As in the game, so `getmetatable(f).__index` hooks work; each method looks at the frame it is called on (tooltip lines, protected frames) at call time. Template children are made when the frame is made.

## Risks

- Chosen values can disagree with the game (the weapon subclass name was one: Syndicator compares them). Each is listed with its basis; #369 and #373 replace guesses with measurements.
- Running Blizzard templates' `OnLoad` by method calls census stubs; harmless, but a real helper may now run where it did not.

## Non-Goals

- The gaps the survey still shows after level 8 (named Blizzard frames' Lua state, more Blizzard Lua, XML fonts, dependency saved variables, bag contents): #377.
- Measured client values and bulk game data: #369, #373.
