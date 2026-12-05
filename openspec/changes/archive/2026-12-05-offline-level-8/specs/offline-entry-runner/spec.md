## MODIFIED Requirements

### Requirement: Runner answers by the plan's offline level
The offline block MAY declare `level`, a whole number from 1 to 8 (`Runner.LEVEL`, the newest). A block without `level` SHALL run at level 1, so its results do not change: `GetBuildInfo` returns interface 11507 and `issecurevariable` returns false for every name. At level 2 and above the runner SHALL make `GetBuildInfo` return, as its interface number, the number on the TOC's `## Interface:` line, and the key SHALL count only at the start of a line, so the same text inside another line, such as `## Notes:`, is ignored. When the line lists several numbers, the first one SHALL be used. At level 2 and above `issecurevariable` SHALL return true for each global the fake client set up before addon code ran, and false with "Addon" for any other global. Level 3 SHALL add the game's load order (see "Level 3 loads the addon as the game does"), level 4 the event list and the clock (see "Level 4 checks events against the client" and "Level 4 runs timers on a virtual clock"), level 5 the client's surface (see "Level 5 gives the client's real surface"), and level 8 the default answers, dependencies and XML frames (see the level 8 requirements). Any other `level`, a `reload` step, `groups` or `savedVariables` below level 3, and a `wait` step below level 4, SHALL fail the load step and no addon file SHALL run. The JSON result SHALL carry the level and the interface the addon read. `ct.py offline` SHALL print a warning to stderr when the block has no `level`.

#### Scenario: Era and Forever interfaces at level 2
- **WHEN** a block with `level: 2` names a TOC that says `## Interface: 11509`, and another names one that says `## Interface: 16001`
- **THEN** the addon reads 11509 in the first run and 16001 in the second, and the JSON result carries that number

#### Scenario: Block without a level
- **WHEN** a block has no `level`
- **THEN** the addon reads interface 11507, `issecurevariable("CreateFrame")` is false, and `ct.py offline` prints the level warning

#### Scenario: Unknown level
- **WHEN** a block says `level: 9`
- **THEN** the load step fails with "offline level 9 is not supported" and no addon file runs

#### Scenario: Reload below level 3
- **WHEN** a block at level 2 holds a `reload` step
- **THEN** the load step fails and no addon file runs

#### Scenario: Level 2 sends no login events
- **WHEN** a block at level 2 fires ADDON_LOADED in an `event` step
- **THEN** the handler runs once, and `IsLoggedIn()` is true during load

#### Scenario: Wait below level 4
- **WHEN** a block at level 3 holds a `wait` step
- **THEN** the load step fails with "a wait step needs offline level 4" and no addon file runs

## ADDED Requirements

### Requirement: Level 8 widget methods answer their documented types
At level 8 a widget method the fake client does not model SHALL answer neutral values of the types Blizzard's generated documentation gives it (`tools/clients/widget-returns.json`; the values are in `docs/contracts.md`). Each widget type SHALL share one metatable whose `__index` is its method table, and a key that is no method of a known type SHALL read nil. Level 7 SHALL answer as before.

#### Scenario: Children and anchoring
- **WHEN** a hook makes two frames with a parent and anchors a secure button to a frame out of combat
- **THEN** `GetChildren` lists both and the anchor raises nothing

#### Scenario: A getter at level 8 and level 7
- **WHEN** a hook reads `CreateFrame("Frame"):GetFrameLevel()` at level 8 and at level 7
- **THEN** it reads a number at level 8 and the stub frame at level 7

#### Scenario: The shared method table
- **WHEN** a hook calls `getmetatable(a).__index.SetScript(b, "OnShow", h)` and adds a method to that table
- **THEN** `b:GetScript("OnShow")` is `h` and every frame of the type has the new method

### Requirement: Level 8 loads the addons the TOC needs
At level 8 the runner SHALL load each addon the TOC's dependency lines name (required: `Dependencies`, `RequiredDeps`, `Dep*`; optional: `OptionalDeps`) before the addon, from a sibling folder, firing its `ADDON_LOADED` after its files. CheckThat and `Blizzard_` addons SHALL be left out. A missing required dependency SHALL fail the load step; a missing optional one SHALL be skipped. The reports SHALL stay the addon's own.

#### Scenario: A dependency loads first
- **WHEN** an addon whose TOC says `## Dependencies: L8Parent` loads at level 8
- **THEN** L8Parent's files run first, `ADDON_LOADED` fires for L8Parent then for the addon, and L8Parent was not loaded while its own files ran

#### Scenario: A missing required dependency
- **WHEN** the dependency's folder is not there
- **THEN** the load step fails with a message that names it, and level 7 loads the addon alone

### Requirement: Level 8 reads the TOC as the client does
At level 8 a TOC line's variables (`[Family]`, `[Game]`, `[TextLocale]`) and inline load conditions SHALL read as the client does (Era: Classic, Vanilla, enUS; Forever: Mainline, Camelot, enUS). A path SHALL be allowed into a sibling addon folder and refused beyond the addons folder. A listed file the disk lacks SHALL be skipped with a warning.

#### Scenario: A missing file
- **WHEN** a TOC lists a file the disk lacks
- **THEN** the addon loads and `warnings` says the game skips that file

#### Scenario: Conditions and variables
- **WHEN** a TOC lists `[Game]/Game.lua`, `OnlyVanilla.lua [AllowLoadGameType vanilla]` and `German.lua [AllowLoadTextLocale deDE]`
- **THEN** Era loads `Vanilla/Game.lua` and `OnlyVanilla.lua`, Forever loads `Camelot/Game.lua`, and neither loads `German.lua`

### Requirement: Level 8 builds frames from XML and templates
At level 8 an addon's XML files SHALL load in TOC order: a virtual widget SHALL become a template, another widget SHALL be made with its parent, name and templates, and an inline `<Script>` body SHALL run. A frame's templates SHALL apply inherited templates first, then mixins, key values, children by `parentKey` and `parentArray`, and handlers; `OnLoad` SHALL run once the frame is built. Blizzard's templates come from `tools/clients/templates.json` and their inline bodies SHALL NOT run.

#### Scenario: An addon's XML frame
- **WHEN** an addon's XML defines a virtual template with a mixin, key values, children and `OnLoad` by method, and a frame that inherits it with an inline `OnEvent`
- **THEN** the frame has the key values, the children by key, its `OnLoad` ran once and its `OnEvent` sets the global the body names

#### Scenario: A Blizzard template
- **WHEN** a frame is made from `MinimalScrollBar` and an edit box from `SearchBoxTemplate`
- **THEN** the scroll bar has `Event.OnScroll` and the edit box has `Instructions`

### Requirement: Level 8 gives default answers
At level 8, where the client has a function and level 7 left a stub that answers nothing, the fake client SHALL answer as an idle character in Stormwind City with default settings (`tests/fake_defaults.lua`, `tests/fake_encoding.lua`, `tests/fake_blizzard.lua`). A mock SHALL win over a default. `docs/contracts.md` SHALL list each value and its basis.

#### Scenario: Settings and messages
- **WHEN** a hook sets a CVar, registers an addon message prefix, sends a message and registers a Settings setting
- **THEN** `CVAR_UPDATE` fires, `ctx.addonSent()` holds the message, and the setting reads and writes its table

#### Scenario: Defaults and level 7
- **WHEN** a hook reads `UnitGUID("player")`, `IsInGroup()` and `GetCVar("minimapZoom")` at level 8 and `UnitGUID("player")` at level 7
- **THEN** level 8 answers a GUID, false and "0", and level 7 answers nothing

#### Scenario: A mock wins
- **WHEN** a block mocks `UnitLevel` to 12
- **THEN** `UnitLevel("player")` is 12

### Requirement: ct test runs level 8 and a test may keep level 7
`ct test` SHALL run each test at the newest level unless its options hold `level` (a whole number from 7 to the newest). `ct.API` SHALL be 2. At level 8 `ctx.addonSent()` SHALL return the addon messages sent so far, each `{ prefix, message, chatType, target }`.

#### Scenario: A test keeps level 7
- **WHEN** a test file has a test with `{ level = 7 }`, one without, and one with `{ level = 9 }`
- **THEN** the first runs at level 7, the second at level 8, and the file fails with "level is a whole number from 7 to 8"
