## MODIFIED Requirements

### Requirement: Offline command runs a plan's block
`ct.py offline <plan>` SHALL run the plan's offline block in the runner, resolving `toc` inside the folder given by `--addons` (default: the folder above the CheckThat checkout) and refusing a `toc` that leaves it. It SHALL print JUnit with one case for each step, exit 1 when a step fails, and exit 2 when the plan has no block, is not valid or the run cannot start.

#### Scenario: Wrong return
- **WHEN** a call step expects a value the entry does not return
- **THEN** that case fails and the exit code is 1

#### Scenario: Matching plan
- **WHEN** every step matches
- **THEN** the exit code is 0

#### Scenario: No block
- **WHEN** the plan has no offline block
- **THEN** the command exits 2 and says so

#### Scenario: A TOC path that does not resolve
- **WHEN** a plan's `offline.toc` names `other-folder/MyAddon/MyAddon_Vanilla.toc` and `--addons .` holds no such file
- **THEN** the command exits 2 with `offline.toc other-folder/MyAddon/MyAddon_Vanilla.toc was not found under --addons .`, and no saved-variable error

#### Scenario: Missing plan TOC
- **WHEN** the selected plan TOC is missing
- **THEN** the command SHALL exit 2 before launching the runner and identify `offline.toc` or `offline.tocs.<client>`, its path and the `--addons` folder.

### Requirement: Only listed APIs can be mocked
The runner SHALL hold a closed list of mockable API names, and below offline level 5 a mock SHALL name a function on that list. A mock outside the level’s allowed functions SHALL stop the run before the addon loads and fail with the name and "is not on the allow list". A plan cannot extend the list or override surface exclusions.

#### Scenario: Unlisted mock
- **WHEN** a plan mocks `loadstring`, at any level
- **THEN** the run fails before any addon file loads and nothing is replaced

#### Scenario: A surface function at level 5
- **WHEN** a level 5 block on an Era TOC mocks `GetSpellInfo`, which the closed list does not name, and the same mock runs at level 4
- **THEN** the level 5 run calls the mock, and the level 4 run fails with "mock GetSpellInfo is not on the allow list"

#### Scenario: The fake client's model
- **WHEN** a level 5 block mocks `InCombatLockdown`, `hooksecurefunc` or `C_Timer.After`
- **THEN** the run fails before load with "is not on the allow list"

#### Scenario: Surface mock eligibility
- **WHEN** the plan selects level 5 or above
- **THEN** At level 5 and up a mock MAY also name any function the client's surface lists, except Lua's own functions (the base library, the `string`, `table`, `math`, `bit`, `coroutine`, `os`, `io`, `debug` and `jit` tables, and the game's aliases of them such as `strsub`) and the functions the fake client's security, combat and timer model rests on (`CreateFrame`, `hooksecurefunc`, `issecurevariable`, `issecure`, `securecall`, `securecallfunction`, `secureexecuterange`, `forceinsecure`, `InCombatLockdown`, `RunScript`, `seterrorhandler`, `geterrorhandler` and `C_Timer`).

### Requirement: Runner answers by the plan's offline level
The offline block MAY declare `level`, a whole number from 1 to 9 (`Runner.LEVEL`, the newest). A block without `level` SHALL run at level 1, so its results do not change: `GetBuildInfo` returns interface 11507 and `issecurevariable` returns false for every name. The JSON result SHALL carry the level and the interface the addon read. `ct.py offline` SHALL print a warning to stderr when the block has no `level`.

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

#### Scenario: Interface selection
- **WHEN** the runner resolves the interface from level 2 onward
- **THEN** the runner SHALL use the first number on a line starting with `## Interface:` unless a client was selected. It SHALL ignore embedded keys in `## Notes:`. From level 5 the selected surface supplies the reported interface.

#### Scenario: Initial global security
- **WHEN** the addon queries a global from level 2 onward
- **THEN** At level 2 and above `issecurevariable` SHALL return true for each global the fake client set up before addon code ran, and false with "Addon" for any other global.

#### Scenario: Cumulative runner capabilities
- **WHEN** the author increases the level
- **THEN** Level 3 SHALL add the game's load order (see "Level 3 loads the addon as the game does"), level 4 the event list and the clock (see "Level 4 checks events against the client" and "Level 4 runs timers on a virtual clock"), level 5 the client's surface (see "Level 5 gives the client's real surface"), level 8 the default answers, dependencies and XML frames (see the level 8 requirements), and level 9 the typed defaults, the state models, the widget state, Blizzard's UI Lua and the recorded and measured data (see the level 9 requirements).

#### Scenario: Unsupported features at preflight
- **WHEN** the runner checks the plan
- **THEN** an invalid level, `reload`, `groups` or `savedVariables` below level 3, or `wait` below level 4 SHALL fail the load step before any addon file runs.

### Requirement: Runner scans addon files for Lua 5.1 differences
Before any addon file runs, the runner SHALL scan every file the TOC loads, XML and libraries included, with `tools/lua51_check.lua`. A finding SHALL fail the load step with the text `file:line: message` and no addon file SHALL run, except a warning.

#### Scenario: A file uses goto
- **WHEN** an addon file holds a `goto` statement
- **THEN** the load step fails with the file, the line and a message that Lua 5.1 rejects goto

#### Scenario: goto as a name
- **WHEN** a file holds `local goto = 1`
- **THEN** the scan reports nothing

#### Scenario: goto name before a call
- **WHEN** a file holds `local x = goto` and `foo()` on the next line
- **THEN** the scan reports nothing

#### Scenario: Nested long bracket
- **WHEN** a `[[ ]]` string or comment holds another `[[`
- **THEN** the scan reports that Lua 5.1 rejects the nesting, and `[=[ ]=]` is not reported

#### Scenario: Comments and long strings
- **WHEN** `goto`, a label or an escape appears only in a comment or a long string
- **THEN** the scan reports nothing

#### Scenario: An escape the game reads as a letter
- **WHEN** an addon file holds `"Interface\Minimap"` and `"\x41"`
- **THEN** the file loads, the strings are `"InterfaceMinimap"` and `"x41"` as in the game, and `warnings` names each escape with its file and line

#### Scenario: Syntax findings
- **WHEN** the scanner examines a source file
- **THEN** The scanner SHALL report `goto` used as a statement, `::name::` labels, the `\x`, `\z` and `\u{` escapes in short strings, any other escape Lua 5.1 does not know (such as `\M`) and, for the whole numeral, the `LL`, `ULL` and `i` number suffixes, hex numbers with a fraction or `p` exponent, `0b` binary numbers and `_` inside a number, and a `[[` nested inside a level-0 long string or comment, each with its own message.

#### Scenario: Short string compatibility
- **WHEN** a short string contains an unknown escape
- **THEN** The escape findings SHALL be warnings: the game reads such an escape as the plain letter and loads the file. The runner SHALL load a file with a warning from the text Lua 5.1 reads (each such backslash dropped, lines unchanged), and SHALL put the warnings in its result as `warnings`.

#### Scenario: Lexical boundaries
- **WHEN** the scanner distinguishes code from text
- **THEN** It SHALL count `\r\n`, `\n\r` and a lone `\r` as one line end, so a `--` comment ends at any of them. It SHALL skip comments and long strings, and SHALL accept `goto` used as a name, including after `=`, `,`, `(`, `return` or an operator.

### Requirement: Offline command prints the nil-read report
After its summary, `ct.py offline` SHALL print the report of nil reads to stderr and put the same text in suite-level JUnit `<system-out>`, with `interface` and, when known, `build` in `<properties>`. It SHALL read census manifests from `tests/manifests/*.json`. The report SHALL return the selected build even when no name was read as nil. The report SHALL NOT change counts or exit codes.

#### Scenario: No manifest
- **WHEN** no manifest matches the interface
- **THEN** one sorted list of names is printed

#### Scenario: One manifest
- **WHEN** one manifest has the run's interface
- **THEN** the names are split into present and absent for its build, and JUnit properties name the build

#### Scenario: Several builds
- **WHEN** two manifests have the run's interface and `--build` is not given
- **THEN** the multiple-builds message is printed and `--build` with one of them selects it

#### Scenario: Manifest selection
- **WHEN** the command searches for a matching census
- **THEN** Manifests SHALL be filtered by the run's interface first; `--build` then picks among those, and a `--build` that matches none exits 2 with a message.

#### Scenario: Census categories
- **WHEN** one build matches or is selected
- **THEN** With one manifest for the interface, or one picked with `--build`, it SHALL list the names present in that census, the names that addon code had set in that census session (`insecure`), and the names absent from it.

#### Scenario: Unclassified results
- **WHEN** the command cannot select a unique census without a build argument
- **THEN** With no manifest it SHALL list the names sorted. With several builds for the interface and no `--build`, it SHALL print "Interface N matches multiple builds. Showing unclassified names." and list the names unclassified.

### Requirement: Level 3 loads the addon as the game does
At level 3 the runner SHALL read the names on the TOC's `## SavedVariables` and `## SavedVariablesPerCharacter` lines and set each to nil before the files run. After the last file it SHALL assign each name that `savedVariables` holds, and leave the others as the files set them. With `## LoadSavedVariablesFirst: 1` it SHALL assign them before the first file. A `savedVariables` name the TOC does not declare SHALL fail the load step.

#### Scenario: File-scope write is lost
- **WHEN** an addon sets its saved variable at file scope and `savedVariables` holds a value for it
- **THEN** an entry called after load returns the saved value, not the file-scope value

#### Scenario: First login keeps the default
- **WHEN** `savedVariables` holds no value for a declared name
- **THEN** the value the file set is kept

#### Scenario: Login order
- **WHEN** an addon records the events it receives and `IsLoggedIn()` at each
- **THEN** it saw ADDON_LOADED with its folder name and `false` (no `Bindings.xml`) and `IsLoggedIn()` false, then VARIABLES_LOADED, PLAYER_LOGIN, PLAYER_ENTERING_WORLD with `true, false` and SPELLS_CHANGED

#### Scenario: Dispatch after saved variables
- **WHEN** the runner finishes the initial load
- **THEN** it SHALL dispatch ADDON_LOADED (folder name, presence of `Bindings.xml`), VARIABLES_LOADED, PLAYER_LOGIN, PLAYER_ENTERING_WORLD (`true, false`) and SPELLS_CHANGED in order to registered frames. `IsLoggedIn()` SHALL change from false to true at PLAYER_LOGIN and stay true through PLAYER_LOGOUT.

#### Scenario: Lifecycle handler errors
- **WHEN** the runner dispatches a load event
- **THEN** An event that no frame registered SHALL NOT fail the run. A handler that throws SHALL fail the load step with the event's name.

### Requirement: Reload step loads the addon fresh
A `reload` step SHALL fire PLAYER_LEAVING_WORLD, ADDONS_UNLOADING (`false` for a client that stays open) and PLAYER_LOGOUT in order before copying the declared saved variables. The runner SHALL start a fresh load with the copies and dispatch PLAYER_ENTERING_WORLD with `false, true` in the login sequence.

#### Scenario: State survives only in saved variables
- **WHEN** an entry sets a saved variable and a local upvalue, and a reload step follows
- **THEN** a later call sees the saved value and the upvalue's first value

#### Scenario: Logout write is kept
- **WHEN** a PLAYER_LOGOUT handler writes to a saved variable
- **THEN** after the reload the addon reads that value

#### Scenario: A global that is not saved is gone
- **WHEN** the addon set a global that the TOC does not declare
- **THEN** after the reload that global is nil until the files set it again

#### Scenario: Saved value types
- **WHEN** the runner copies saved data
- **THEN** it SHALL keep strings, numbers, booleans and tables with string, number or boolean keys. It SHALL omit functions, userdata, threads and metatables.

#### Scenario: Saved reference handling
- **WHEN** the runner serializes a saved variable
- **THEN** Two references to one table SHALL come back as two tables, and a reference to a table that holds it SHALL be dropped. A nil name SHALL not be written.

#### Scenario: Fresh addon state
- **WHEN** the runner finishes saving the old load
- **THEN** The runner SHALL then load the addon fresh: globals the addon set, its frames, its registered entries and its upvalues SHALL be gone. It SHALL assign the copies and fire the login events with PLAYER_ENTERING_WORLD `false, true`. Mocks SHALL be set again, and their counts SHALL go on.

### Requirement: Level 4 checks events against the client
At level 4 the runner SHALL read the event list of the client the TOC's interface names: `tools/events/era.json` below 16000 and `tools/events/forever.json` from 16000. A missing list SHALL fail the load step. Below level 4 any event name SHALL register and fire.

#### Scenario: Unknown event registered
- **WHEN** addon code at level 4 registers `NOT_AN_EVENT`
- **THEN** the call raises the unknown-event error, and registering `MERCHANT_SHOW` works

#### Scenario: Unknown event step
- **WHEN** a level 4 block fires `NOT_AN_EVENT`
- **THEN** the load step fails with "the client has no event NOT_AN_EVENT" and no addon file runs

#### Scenario: Missing value
- **WHEN** a level 4 block fires `BAG_UPDATE` with no values
- **THEN** the load step fails and names the event, the values it carries and the values the step gives

#### Scenario: Registration checks
- **WHEN** a frame registers an event at level 4 or above
- **THEN** `RegisterEvent` and `RegisterUnitEvent` SHALL raise `Frame:RegisterEvent(): Attempt to register unknown event "NAME"` for an event the list lacks.

#### Scenario: Event payload checks
- **WHEN** a plan requests an event at level 4 or above
- **THEN** Before any addon file runs, an `event` step SHALL fail the load step when the list lacks its event, or when the event is documented and the step gives more values than the event carries or fewer than it always carries.

### Requirement: Level 4 runs timers on a virtual clock
At level 4 `GetTime` SHALL start at 1 and `time()` at a fixed epoch, and both SHALL follow a virtual clock. A `wait` step SHALL move the clock on by its seconds and run each `C_Timer.After`, `C_Timer.NewTimer` and `C_Timer.NewTicker` callback that comes due, in order of due time and then of creation, with the clock at each callback's due time. Below level 4 `GetTime` SHALL stay 1 and timers SHALL only queue.

#### Scenario: Timer fires on time
- **WHEN** an entry schedules `C_Timer.After(2, fn)` and the block waits 1.5 seconds, then 0.5 seconds more
- **THEN** `fn` has not run after the first wait and has run with `GetTime()` 3 after the second

#### Scenario: Ticker and cancel
- **WHEN** a ticker of 1 second with 3 iterations and a cancelled timer are made, and the block waits 10 seconds
- **THEN** the ticker ran 3 times and the cancelled timer never ran

#### Scenario: Reload
- **WHEN** a timer is pending and the block waits 2 seconds, then reloads
- **THEN** `GetTime()` is 3 after the reload and the timer never runs

#### Scenario: Timer callbacks
- **WHEN** a timer schedules work during a wait
- **THEN** A callback a timer makes SHALL run in the same wait when it comes due.

#### Scenario: Timer handles
- **WHEN** the addon creates a timer or ticker
- **THEN** `NewTimer` and `NewTicker` SHALL return a handle with `Cancel` and `IsCancelled` and pass it to the callback, and a ticker SHALL stop after its iterations.

#### Scenario: Timer errors
- **WHEN** a callback fails
- **THEN** A callback that throws SHALL fail the wait step with the error after the other callbacks ran.

#### Scenario: Timer lifetime
- **WHEN** a group starts or reloads
- **THEN** The clock SHALL go on across a reload, its timers SHALL not, and each group SHALL start at 1.

### Requirement: Level 5 gives the client's real surface
At level 5 the runner SHALL build the fake client with the surface of the client the TOC's interface names, `tools/clients/era.json` below 16000 and `tools/clients/forever.json` from 16000, and a missing surface SHALL fail the load step. Only the surface's global functions and `C_` functions SHALL exist. `GetBuildInfo` SHALL return the surface's build and interface.

#### Scenario: Function only on another client
- **WHEN** a level 5 block names a Forever TOC
- **THEN** `GetItemInfo` is nil and `C_Item.GetItemInfo` is a function

#### Scenario: Method typo
- **WHEN** addon code at level 5 reads `SetPointt` on a frame made with `CreateFrame("Frame")`
- **THEN** it reads nil, and at level 4 it reads a function

#### Scenario: Mock of a missing function
- **WHEN** a level 5 block on a Forever TOC mocks `GetItemInfo`
- **THEN** the load step fails with "mock GetItemInfo: the forever client has no such function"

#### Scenario: Surface functions
- **WHEN** the addon looks up a function
- **THEN** A function the surface lists that the fake client does not model SHALL be a stub that returns nothing, and a Lua alias such as `strsub` or `tinsert` SHALL be the Lua function.

#### Scenario: Widget surface
- **WHEN** the addon creates a widget
- **THEN** A frame of a listed widget type made without a template SHALL have only that type's methods.

#### Scenario: Unavailable mock
- **WHEN** a plan names a mock
- **THEN** A mock of a function the surface lacks SHALL fail the load step before any addon file runs.

### Requirement: The fake client's Lua helpers follow the game
At level 7 the fake client SHALL implement the documented game helpers. Levels 5 and 6 SHALL retain their previous helpers. Secure calls SHALL invoke their targets at every level.

#### Scenario: strsplit splits on each byte
- **WHEN** code calls `strsplit("ab", "1ab2")` and `strsplit(":", "a:b:c", 2)`
- **THEN** they return `"1", "", "2"` and `"a", "b:c"`

#### Scenario: securecall with an error handler
- **WHEN** an addon sets its own handler with `seterrorhandler` and calls `securecall` on a function that raises
- **THEN** the handler gets the error and `securecall` returns nothing

#### Scenario: Game helper implementations
- **WHEN** the addon uses a level 7 helper
- **THEN** At level 7 the fake client SHALL give `wipe`, `strsplit`, `strtrim`, `strjoin`, `strconcat`, `string.split`, `string.trim`, `string.join` and `table.wipe` the behavior the wiki documents for the game's C functions, and the helpers Blizzard defines in Lua (`CopyTable`, `tContains`, `tIndexOf`, `tInvert`, `tDeleteItem`, `Clamp`, `Round`, `Lerp`, `Saturate`, `GenerateClosure`, `nop`, `CreateColor` with `ColorMixin`, `GetClassColor` and the others `docs/authoring-plans.md` lists) SHALL follow Blizzard_SharedXMLBase and Blizzard_SharedXML.

#### Scenario: Secure function dispatch
- **WHEN** an addon makes a secure call at any level
- **THEN** `securecall(fn or name, ...)`, `securecallfunction` and `secureexecuterange` SHALL call the function and return its values at every level; an error SHALL go to the current error handler and the call SHALL return nothing.

### Requirement: Level 7 has the client's measured game data
At level 7 the fake client SHALL populate missing globals from the revision 2 census surface and use measured script support. A global already set SHALL stay. Levels 6 and below SHALL retain their prior behavior.

#### Scenario: Project id
- **WHEN** a level 7 hook reads `WOW_PROJECT_ID` on Era
- **THEN** it reads 2, and nil at level 6

#### Scenario: Named frame
- **WHEN** a level 7 hook reads `Minimap`
- **THEN** it is a frame, and the same frame on the next read

#### Scenario: Census object construction
- **WHEN** the addon reads measured globals at level 7
- **THEN** At level 7 the fake client SHALL take from the client surface (a rev 2 census slice): the game's number, boolean and string globals, every enum with its values, the tables beyond `C_` built from their member types (a function a stub that returns nothing, a table one level down from `nested`, the numbers, booleans and strings from `fields`, a `#<n>` key as the number n), and the named frames, each made of its measured object type with its child keys the first time it is read and kept from then on. `HasScript` SHALL answer from the measured scripts.

### Requirement: Level 7 frames, events and clocks answer as the game's do
At level 7 a frame's `GetName` SHALL return its name or nil, `GetParent` its parent, `GetAttribute` what `SetAttribute` stored, `GetScript` the handler, `GetAlpha`, `GetScale`, `GetID` and `GetValue` numbers, `GetChecked` a boolean, and `IsProtected` whether a secure template made it. A block at level 6 or below SHALL get the answers it got before level 7.

#### Scenario: A named frame at levels 6 and 7
- **WHEN** a hook makes `CreateFrame("CheckButton", "CTL7Check")` and reads `GetName()`
- **THEN** it reads `"CTL7Check"` at level 7 and a stub frame at level 6

#### Scenario: OnUpdate on the clock
- **WHEN** a shown frame has an `OnUpdate` script and a hook calls `ctx.advance(1)` at level 7
- **THEN** the script runs 32 times and its `elapsed` values add up to 1, and at level 6 it does not run

#### Scenario: Combat events
- **WHEN** a frame registered PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED and a level 7 hook calls `ctx.combat(true)`, then `ctx.combat(false)`
- **THEN** both handlers read `InCombatLockdown()` as false, and at level 6 neither event fires

#### Scenario: Frame subscriptions
- **WHEN** a level 7 addon registers or hooks events
- **THEN** `UnregisterAllEvents` SHALL clear the frame's events, `RegisterAllEvents` SHALL give it every event and return nothing, and `IsEventRegistered` SHALL return true and the units, or false, and false for an event the frame gets only through `RegisterAllEvents` (measured in game). A `HookScript("OnEvent")` hook SHALL run after the handler.

#### Scenario: Frame updates
- **WHEN** a level 7 test advances time
- **THEN** Each `wait` step and `ctx.advance` SHALL move the clock in frames of 1/32 second and, after the timers due in each frame, run `OnUpdate(self, elapsed)` for each visible frame. `GetTimePreciseSec`, `debugprofilestop` and `date` SHALL follow the virtual clock.

#### Scenario: Combat transitions
- **WHEN** a level 7 test changes combat state
- **THEN** `ctx.combat(true)` SHALL fire PLAYER_REGEN_DISABLED and then set the lockdown; `ctx.combat(false)` SHALL clear it and then fire PLAYER_REGEN_ENABLED; in both, the state drivers SHALL resolve after the event handlers, in the same call (measured in game).

#### Scenario: Addon metadata
- **WHEN** a level 7 addon queries load status or TOC fields
- **THEN** `C_AddOns.GetAddOnMetadata` SHALL answer the `Title`, `Notes`, `Author`, `Version` and `X-` fields of the addon's TOC and CheckThat's, and `C_AddOns.IsAddOnLoaded` SHALL answer for both.

### Requirement: Hook steps run the developer's Lua
From level 5 a block MAY name a `hooks` file. The runner SHALL load it once, after the other load checks pass and before the addon loads, and it SHALL return a table of functions. A global the hooks file reads as nil SHALL NOT be in the nil-read report.

#### Scenario: A hook reads the addon's namespace
- **WHEN** a hook returns `ctx.ns.count` after an event step, and the step expects `returns: [1]`
- **THEN** the step passes when the addon's handler set `ns.count` to 1

#### Scenario: A hook that raises
- **WHEN** a hook calls `ctx.eq(2, 3, "rows")`
- **THEN** the step fails with "rows: expected 3, got 2"

#### Scenario: A missing hook
- **WHEN** a step names `setup` and the hooks file has no `setup`
- **THEN** the load step fails with "hook setup is not in" and the file's path, and no addon file runs

#### Scenario: Hook execution
- **WHEN** the runner reaches a hook step
- **THEN** A `{ hook: name }` step SHALL call `hooks[name](ctx, ...)` with the step's `args`, and SHALL judge `returns` and `throws` as for a `call` step; with neither, a hook that returns passes and a hook that raises fails with the error text.

#### Scenario: Hook preflight
- **WHEN** the runner validates the hooks file and step names
- **THEN** A missing file, a file that raises or returns no table, a step naming a function the table lacks, or a hook step without a hooks file SHALL fail the load step before any addon file runs.

#### Scenario: Hook isolation
- **WHEN** the runner switches between hook and addon code
- **THEN** While a hook runs, every global hidden from addon code SHALL hold the host's value, `require`, `dofile` and `loadfile` included; addon code run through `ctx.fire` or `ctx.advance` SHALL see the hidden names as addon code does, and the addon's own values of those names SHALL be kept across a hook.

### Requirement: The hook context is a public API
Each hook and `ct test` test SHALL receive a `ctx` with `ns` (the current load’s private namespace), `client` (`era` or `forever`) and `level`. Fields SHALL only be added, never removed or changed in meaning.

#### Scenario: Combat and the clock from a hook
- **WHEN** a hook calls `ctx.combat(true)`, then `ctx.advance(2)`
- **THEN** `InCombatLockdown()` is true in the addon's timer callback that comes due

#### Scenario: A reload from a test
- **WHEN** a test sets a saved variable through the addon, then calls `ctx.reload()`
- **THEN** the addon's new load reads the value, and `ctx.ns` is the new namespace

#### Scenario: An entry from a hook
- **WHEN** the addon registered `CheckThat.Entry("MyAddon", "count", fn)` and a hook calls `ctx.entry("count")`
- **THEN** it returns what `fn` returns, and `ctx.entry("nope")` returns nil

#### Scenario: Context events and time
- **WHEN** the caller drives the fake client
- **THEN** `fire(event, ...)` SHALL return the number of frames and raise on handler or level 4 validation errors. `advance(seconds)` SHALL run due timers and propagate errors. `combat(on)` SHALL change combat state, firing PLAYER_REGEN_DISABLED before lockdown and PLAYER_REGEN_ENABLED after leaving lockdown from level 7.

#### Scenario: Context mock replacement
- **WHEN** the caller uses `mock(api, rules)`
- **THEN** it SHALL replace answers from the next call through the test or group, surviving reload with the same function and group count from `mockCalls(api)`. It SHALL accept block mock shapes including `recording` and raise for invalid shapes, unavailable functions or names outside the allow list.

#### Scenario: Context assertions
- **WHEN** a caller checks a result
- **THEN** `eq(got, want, what)` SHALL check equality and `same(got, want, what)` SHALL compare deeply with cycle protection and report the first differing path. `ok(value, what)` SHALL reject false or nil. `raises(fn, text, what)` SHALL require an error containing the literal text.

#### Scenario: Context reload
- **WHEN** a test or hook calls `reload()` directly
- **THEN** it SHALL perform a reload step and update `ctx.ns` or raise the step error. Calls from a dispatched handler are unsupported.

#### Scenario: Context integration
- **WHEN** a caller uses addon integration methods
- **THEN** `entry(name, ...)` SHALL call the addon’s own entry as addon code, return its values or nil for an absent entry, and raise in combat or on error. `reports()` SHALL return this load’s fact lines from `CheckThat.Report`. `run(event, info)` SHALL be available in `ct test` and raise in an offline block.

### Requirement: ct test runs the developer's own tests
`ct test [folder]` SHALL run each `test_*.lua` and `*_test.lua` in `<folder>/tests` whose text names `ct.test`, in name order, once for each client the folder has a TOC for, each file and client in its own process, at the runner's newest level.

#### Scenario: Both clients
- **WHEN** a folder has `MyAddon_Vanilla.toc` (11507) and `MyAddon_Camelot.toc` (16001) and one test
- **THEN** `ct test` runs the test twice, once with each TOC, and prints a line for `era` and one for `forever`

#### Scenario: A failing test
- **WHEN** a test calls `ctx.eq(ctx.ns.count, 2, "count")` and the addon set 1
- **THEN** its line says FAIL with "count: expected 2, got 1" and the command exits 1

#### Scenario: A file picks its mocks by client
- **WHEN** a test file reads `ct.client` at file scope to choose a mock, and registers a second test with `clients = { "forever" }`
- **THEN** the first test runs on Era and Forever with that client's mock, the second runs on Forever only, and `clients = { "retail" }` fails the file

#### Scenario: A file that raises at load
- **WHEN** a test file raises before it registers a test
- **THEN** the file fails for that client with the error text, and the other files still run

#### Scenario: Tests outside the addon folder
- **WHEN** a repo keeps `MyAddon/` and its tests in `tests/ct/test_bags.lua`, and runs `ct test MyAddon --tests tests/ct`
- **THEN** `ct test` runs `test_bags.lua` and not `MyAddon/tests/test_*.lua`, and a `--tests` folder that is missing or has no `test_*.lua` exits 2

#### Scenario: A run from a test
- **WHEN** an addon's `OnRun` function sets test mode at `start` and clears it at `end`, and a test calls `ctx.run("start", { plan = "Bags" })`, then `ctx.run("end")`
- **THEN** test mode is on, `CheckThat.ActiveRun` returns "Bags", then test mode is off, and the callback got `start` and `end` with reason `ended`

#### Scenario: CheckThat loads after the addon
- **WHEN** a test has `checkThat = "late"` and the addon looks for `CheckThat` at `ADDON_LOADED` for `"CheckThat"` and at `PLAYER_LOGIN`
- **THEN** `CheckThat` is nil while the addon's files run, at its own `ADDON_LOADED` and in its handler for CheckThat's, and the addon finds it at `PLAYER_LOGIN`

#### Scenario: Tests next to another runner's
- **WHEN** `tests/` holds `bags_test.lua`, which calls `ct.test`, and `merchant_test.lua`, which the addon's own harness runs
- **THEN** `ct test` runs `bags_test.lua`, does not run `merchant_test.lua`, and prints "skipped 1 file(s) that do not call ct.test: tests/merchant_test.lua"

#### Scenario: An older CheckThat API
- **WHEN** a test has `checkThat = { api = 3 }` and the addon calls `CheckThat.Commands` only when it exists
- **THEN** `CheckThat.Commands` is nil at file scope and at `PLAYER_LOGIN`, `OnRun` and `Entry` are there, and `CheckThat.API_VERSION` is 3

#### Scenario: TOC resolution
- **WHEN** the command discovers client targets
- **THEN** The client of a TOC SHALL come from its `## Interface:` numbers (10000 to 15999 Era, 16000 to 19999 Forever, any other left out), and each client SHALL run with its own number. When two TOCs claim a client, the suffix that client reads (`_Vanilla` or `_Classic`, `_Camelot`) SHALL win, then any other suffix, then the plain name, then the first by name. The addon's name SHALL be the folder's when a TOC is named after it, else the name the TOC files share.

#### Scenario: Test process isolation
- **WHEN** the command starts a file for one client
- **THEN** Each process SHALL write its result apart from what the test file writes, which the command SHALL show under the file's lines; a process that runs longer than 300 seconds SHALL be stopped and fail. Nil reads of any file in the addon's `tests/` folder SHALL NOT be in the report, and `require` SHALL find files there.

#### Scenario: Test file API
- **WHEN** a test file starts
- **THEN** A test file SHALL get `ct` as its `...`, with `ct.test(name, [options,] fn)`, `ct.API` (7), `ct.client` (`era` or `forever`, the client this run of the file is for) and `ct.interface` (that client's interface number).

#### Scenario: Test options and isolation
- **WHEN** a file registers a test
- **THEN** Each test SHALL get a fresh load of the addon with `options.mocks` and `options.savedVariables` (the offline block's shapes) and SHALL call `fn(ctx)` with the hook context; it passes when `fn` returns and fails with the error text when it raises or the load fails. `options.clients`, a non-empty list of `era` and `forever` with no gaps, SHALL run the test on those clients only and leave it out, with no line, on the others; any other value fails the file.

#### Scenario: Public integration table
- **WHEN** the test loads CheckThat
- **THEN** The global `CheckThat` SHALL be CheckThat's own public table (`Facts.API()`, built from CheckThat's `Facts`, `Entries` and `RunEvents` for each load, with `Commands` checked by CheckThat's `Plan` rules), so `Report` records only while a run is open. `CheckThat` SHALL NOT be in the nil-read report of a `ct test` run. A standalone offline block SHALL keep its older fake CheckThat.

#### Scenario: Integration load modes
- **WHEN** a test configures the public API
- **THEN** `options.checkThat` SHALL set when it loads: `early` (default, before the addon's first file), `late` (nil while the addon's files run and at its `ADDON_LOADED`; then `ADDON_LOADED("CheckThat", containsBindings)` fires before `VARIABLES_LOADED`, `containsBindings` true when `CheckThat/Bindings.xml` exists, and the global is set after the addon's handlers for it) or `missing`, or SHALL be `{ api = n }`: early, with only the functions of API levels 1 to `n` (`Report` 1, `Entry` 2, `OnRun` and `ActiveRun` 3, `Commands` 4, `Snapshot` 5) and `API_VERSION` `n`, for a whole number `n` from 1 to CheckThat's `API_VERSION`; any other value fails the file.

#### Scenario: Run callback lifecycle
- **WHEN** a test simulates a CheckThat run
- **THEN** `ctx.run("start", info)` SHALL open a run for the addon (`info.plan`, `digest`, `runId`, `addon`, with defaults) and `ctx.run("end", info)` end it (`reason` `ended`, `replaced` or `deleted`), through CheckThat's `RunEvents`: `OnRun` gets the event, `ActiveRun` answers, a `start` while a run is open sends `end` with `replaced` first, the run stays open across `ctx.reload()` and `start` comes again when the addon registers, and `ctx.run` raises when the callback raises, when `end` finds no open run, or for an unknown event or reason; `ctx.reload()` raises when the callback raises at the new load's `start`. An entry or callback that `ctx.entry` or `ctx.run` calls SHALL run under the handler's script-time budget.

#### Scenario: Command results
- **WHEN** the command reports results
- **THEN** The command SHALL print one line for each test and client, the nil-read report for each client, and a summary, and SHALL exit 1 when a test fails and 2 when the folder has no TOC, no test file, no test matches `--name`, or `clients` leaves no test to run on the clients that run.

#### Scenario: Other test runners
- **WHEN** the folder contains files for another runner
- **THEN** A matching file whose text never names `ct.test` as a word (`subject.test` does not count) SHALL be skipped and listed after the nil-read report; when every matching file is skipped the command SHALL exit 2 and say they are for another runner.

#### Scenario: Client and folder filters
- **WHEN** the author selects a client or test folder
- **THEN** `--client` SHALL narrow the run to one client and fail when the folder has no TOC for it. `--tests DIR` SHALL look in `DIR` in place of `<folder>/tests`, `require` SHALL find files in `DIR`, and the command SHALL exit 2 when `DIR` is not a folder or holds no such file.

#### Scenario: Worker scheduling
- **WHEN** the author selects parallel or fail-fast execution
- **THEN** `-j N` / `--jobs N` SHALL run up to `N` file-and-client processes in parallel (default CPU count up to 8, preserving deterministic output order; `N < 1` exits 2). `--fail-fast` SHALL run serially and stop after the first failing test file.

#### Scenario: Strict test failures
- **WHEN** the author requests strict execution
- **THEN** `--strict` SHALL fail the run (exit 1) when an error reaches the default error handler at level 9 (unless the test sets `options.failOnError = false`), when an addon calls an unmodeled stub (excluding typed defaults), or when a global present in a uniquely matched local census manifest is read as nil (emitting a warning when no single manifest matches), and SHALL include the strict failure count in the text summary when non-zero. `options.failOnError` (boolean, `ct.API` 4) SHALL override `--strict` per test at level 9 (`true` fails the test on a handled error; `false` opts out under `--strict`; any non-boolean value fails the file).

#### Scenario: Test output selection
- **WHEN** the author selects an output format or destination
- **THEN** `--format text|json|junit` SHALL select the output format (`text` default; `json` writes a `format: 1` manifest by default, with additive revisions for optional evidence, including `outputs`; `junit` writes XML-safe JUnit with `<system-out>`), and `-o FILE` / `--out FILE` SHALL write the formatted output to `FILE`.
