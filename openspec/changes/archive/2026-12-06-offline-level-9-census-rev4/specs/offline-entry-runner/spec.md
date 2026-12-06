## MODIFIED Requirements

### Requirement: Runner answers by the plan's offline level
The offline block MAY declare `level`, a whole number from 1 to 9 (`Runner.LEVEL`, the newest). A block without `level` SHALL run at level 1, so its results do not change: `GetBuildInfo` returns interface 11507 and `issecurevariable` returns false for every name. At level 2 and above the runner SHALL make `GetBuildInfo` return, as its interface number, the number on the TOC's `## Interface:` line, and the key SHALL count only at the start of a line, so the same text inside another line, such as `## Notes:`, is ignored. When the line lists several numbers, the first one SHALL be used. At level 2 and above `issecurevariable` SHALL return true for each global the fake client set up before addon code ran, and false with "Addon" for any other global. Level 3 SHALL add the game's load order (see "Level 3 loads the addon as the game does"), level 4 the event list and the clock (see "Level 4 checks events against the client" and "Level 4 runs timers on a virtual clock"), level 5 the client's surface (see "Level 5 gives the client's real surface"), level 8 the default answers, dependencies and XML frames (see the level 8 requirements), and level 9 the typed defaults, the state models, the widget state, Blizzard's UI Lua and the recorded and measured data (see the level 9 requirements). Any other `level`, a `reload` step, `groups` or `savedVariables` below level 3, and a `wait` step below level 4, SHALL fail the load step and no addon file SHALL run. The JSON result SHALL carry the level and the interface the addon read. `ct.py offline` SHALL print a warning to stderr when the block has no `level`.

#### Scenario: Era and Forever interfaces at level 2
- **WHEN** a block with `level: 2` names a TOC that says `## Interface: 11509`, and another names one that says `## Interface: 16001`
- **THEN** the addon reads 11509 in the first run and 16001 in the second, and the JSON result carries that number

#### Scenario: Block without a level
- **WHEN** a block has no `level`
- **THEN** the addon reads interface 11507, `issecurevariable("CreateFrame")` is false, and `ct.py offline` prints the level warning

#### Scenario: Unknown level
- **WHEN** a block says `level: 10`
- **THEN** the load step fails with "offline level 10 is not supported" and no addon file runs

#### Scenario: Reload below level 3
- **WHEN** a block at level 2 holds a `reload` step
- **THEN** the load step fails and no addon file runs

#### Scenario: Level 2 sends no login events
- **WHEN** a block at level 2 fires ADDON_LOADED in an `event` step
- **THEN** the handler runs once, and `IsLoggedIn()` is true during load

#### Scenario: Wait below level 4
- **WHEN** a block at level 3 holds a `wait` step
- **THEN** the load step fails with "a wait step needs offline level 4" and no addon file runs

## RENAMED Requirements

- FROM: `### Requirement: ct test runs level 8 and a test may keep level 7`
- TO: `### Requirement: ct test runs the newest level and a test may keep an older one`

## MODIFIED Requirements

### Requirement: ct test runs the newest level and a test may keep an older one
`ct test` SHALL run each test at the newest level unless its options hold `level` (a whole number from 7 to the newest). `ct.API` SHALL be 3. At level 8 and above `ctx.addonSent()` SHALL return the addon messages sent so far, each `{ prefix, message, chatType, target }`. At level 9 the option `state` SHALL set the starting character state, in the shape `ctx.character` takes, and the runner SHALL apply it again at each reload.

#### Scenario: A test keeps level 7
- **WHEN** a test file has a test with `{ level = 7 }`, one with `{ level = 8 }`, one without, and one with `{ level = 10 }`
- **THEN** the first runs at level 7, the second at level 8, the third at level 9, and the file fails with "level is a whole number from 7 to 9"

## ADDED Requirements

### Requirement: Level 9 answers typed defaults
At level 9 a documented game function that no model, mock or measured value answers SHALL answer the neutral value of its documented return types (`tools/clients/function-returns.json`, `tools/clients/undocumented-returns.json`): 0 for a number, `false` for a boolean, `""` for a string, and nil for a nilable value, a table, a structure or an unknown type. The answered-nothing report SHALL keep such a call and mark it `(typed default)`. Level 8 and below SHALL keep their answers.

#### Scenario: A documented count
- **WHEN** a hook reads `C_Container.GetContainerNumSlots(1)` at level 9 and at level 8
- **THEN** level 9 answers 0 and level 8 answers nothing

#### Scenario: The report marks it
- **WHEN** addon code calls `GetTabardCreationCost()` at level 9 on Era
- **THEN** the answered-nothing report lists it, marked as a typed default

### Requirement: Level 9 models the character and client state
At level 9 the fake client SHALL answer the character's calls (gear, bags, auras, group, target, money and the others `docs/addon-tests.md` lists) from one character state, and the `C_*` calls that read client state from one client state. `ctx.character(state)` and `ctx.state(state)` SHALL change the named areas and fire the events the change causes; an unknown area SHALL raise. `ctx.moveCursor` SHALL move the cursor the mouse focus reads. Below level 9 these fields SHALL raise.

#### Scenario: Equipment from a test
- **WHEN** a level 9 test calls `ctx.character({ equipment = { [16] = 19019 } })`
- **THEN** `GetInventoryItemID("player", 16)` answers 19019 and `PLAYER_EQUIPMENT_CHANGED` fires

#### Scenario: Below level 9
- **WHEN** a level 8 test calls `ctx.character({ money = 1 })`
- **THEN** the test fails with "needs offline level 9"

#### Scenario: An idle character
- **WHEN** a level 9 hook reads `C_Container.GetContainerNumSlots(0)` and `GetNumSkillLines()`
- **THEN** they answer 16 and 0

### Requirement: Level 9 widgets keep their state
At level 9 a widget setter SHALL keep its value and the matching getter SHALL answer it; a new widget SHALL answer its type's default, measured where a recording has it. Anchors SHALL apply the frame's scale, and the mouse focus SHALL read frame level and strata.

#### Scenario: A setter is read back
- **WHEN** a level 9 hook calls `SetMovable(true)`, `SetFrameStrata("DIALOG")` and `SetFrameLevel(7)` on a new Button
- **THEN** `IsMovable()` is true, `GetFrameStrata()` is "DIALOG" and `GetFrameLevel()` is 7, and at level 8 the getters answer their typed defaults

### Requirement: Level 9 runs Blizzard's UI Lua from a local source
At level 9, when `CT_UI_SOURCE_ERA` or `CT_UI_SOURCE_FOREVER` (environment, `.ct.env` or `~/.checkthat.env`) names a folder with `Interface/AddOns/Blizzard_*`, the fake client SHALL run that client's utility addons' Lua and let their definitions replace census stubs and ports; a file that fails SHALL be skipped. No Blizzard file SHALL be copied or shipped. Without the variables the fake client SHALL answer as before.

#### Scenario: No source configured
- **WHEN** neither variable is set
- **THEN** a level 9 run answers with the fake client's own helpers

### Requirement: Level 9 answers from recorded and measured data
At level 9 the fake client SHALL read the harvested items, spells, atlases, spell flags, traits, item classes and widgets from `tools/recordings`, then from the block's `recordings` folder, and the values in `tools/clients/measured-values.json`. State models SHALL keep their calls; recorded data SHALL fill only where a model answers nothing or only nils. A measured value SHALL replace only a typed default, a census stub or a chosen "answers nothing".

#### Scenario: Recorded item classes
- **WHEN** a level 9 block names a recordings folder whose item classes file names class 2 "Fixture Weapon"
- **THEN** `GetItemClassInfo(2)` answers "Fixture Weapon", and level 8 does not answer it from the file

#### Scenario: An atlas name
- **WHEN** a level 9 hook reads `C_Texture.GetAtlasInfo("fixture-icon")` and the recording holds `Fixture-Icon`
- **THEN** it answers the recorded table

### Requirement: ct recordings writes the level 9 harvest kinds
`ct recordings` SHALL write `<client>-items.json`, `-spells.json`, `-atlases.json`, `-spellflags.json`, `-traits.json`, `-itemclasses.json` and `-widgets.json` from CTProbe's `/ctp collect` data, leaving out player names, loadouts and other private text. `ct values` and `ct shapes` SHALL import the measured values and shapes, keeping only strings the census, a harvest or an enum holds.

#### Scenario: A collect
- **WHEN** `ct recordings --src <CTProbe.lua> -o <folder>` reads a finished `/ctp collect`
- **THEN** it writes the seven files for the client, and none holds a character name
