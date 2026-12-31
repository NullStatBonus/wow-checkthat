# offline-entry-runner Specification

## Purpose
An offline luajit runner loads an addon under the fake client with API mocks, calls entry points the addon registered, and fires fake events. It reads its own spec file, not a plan, and never runs code from the spec.

## Requirements

### Requirement: Offline runner calls registered entries
The runner SHALL load an addon's TOC files under the fake client and call only entries the addon registered through the stub `CheckThat.Entry`, with literal arguments from a spec file. A call to an unregistered name SHALL fail the step.

#### Scenario: Entry returns the expected values
- **WHEN** a step calls a registered entry with literal arguments and expects returns
- **THEN** the step passes only when the returned values equal the expected values

#### Scenario: Entry is expected to throw
- **WHEN** a step expects a throw and the entry raises an error containing the text
- **THEN** the step passes, and it fails when the entry returns normally

### Requirement: Mocks are data and are reported
The runner SHALL set API mocks from the spec before the addon loads, restore the earlier values when the run ends, count each mock's calls, and mark every step result that ran with a mock. A mock's `args` and `returns` MAY hold tables (JSON objects and lists). A table argument SHALL match by value, and each call SHALL return its own copy of a table return.

#### Scenario: Mock reaches a captured local
- **WHEN** the addon captured a global in a file-scope local and the mock was set before load
- **THEN** the entry that reads the captured local returns the mocked value

#### Scenario: Late mock misses a captured local
- **WHEN** `mockAfterLoad` sets the mock after load
- **THEN** the captured local still returns the original value and a call-time lookup returns the mocked value

#### Scenario: Table return
- **WHEN** a mock of `C_MerchantFrame.GetItemInfo` returns an object, and the addon changes the table it got
- **THEN** the next call returns the object as the mock wrote it

#### Scenario: Table argument
- **WHEN** a mock of `C_AuctionHouse.GetItemSearchResultInfo` lists an itemKey object as its first argument
- **THEN** a call with an equal itemKey gets the mocked return and a call with another itemKey gets nothing

### Requirement: Fake events reach the addon's handlers
The runner SHALL fire a named event with literal arguments at each frame that registered it and has an `OnEvent` script.

#### Scenario: Handler changes addon state
- **WHEN** a step fires a registered event
- **THEN** a later entry call sees the state the handler set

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

### Requirement: Runner follows XML files the TOC lists
The runner SHALL load an XML file named on a TOC line by loading each `Script` and `Include` file it names, in order, with paths relative to that XML file, and with the addon's own name and namespace as for a TOC line. XML comments SHALL be ignored. A `file` path that leaves the addon folder SHALL stop the run before any addon file loads and name the path.

#### Scenario: Libraries load through embeds.xml
- **WHEN** a TOC lists `embeds.xml`, which names a library file and includes a second XML file that names another
- **THEN** both library files load before the next TOC line, and an entry that uses them returns the expected values

#### Scenario: XML path leaves the addon folder
- **WHEN** an XML file the TOC lists names a file with `..` or an absolute path
- **THEN** the run fails with that path and no addon file has run

#### Scenario: Commented-out file
- **WHEN** an XML file holds a `Script` line inside an XML comment
- **THEN** that file does not load

### Requirement: Offline command checks covers against the addon's specs
`ct.py offline` SHALL validate the plan with the addon's spec requirements, as `validate` does, from `--specs` or from the `openspec/specs` folder found above the plan file.

#### Scenario: Plan with covers and a specs folder
- **WHEN** a plan whose steps carry `covers:` names requirements that exist in the specs folder given by `--specs`
- **THEN** the offline block runs

#### Scenario: Plan with covers and no specs folder
- **WHEN** a plan carries `covers:` and no specs folder is given or found
- **THEN** the command exits 2 and says that covers needs the specs folder

### Requirement: Runner answers by the plan's offline level
The offline block MAY declare `level`, a whole number from 1 to 11 (`Runner.LEVEL`, the newest). A block without `level` SHALL run at level 1, so its results do not change: `GetBuildInfo` returns interface 11507 and `issecurevariable` returns false for every name. The JSON result SHALL carry the level and the interface the addon read. `ct.py offline` SHALL print a warning to stderr when the block has no `level`.

#### Scenario: Era and Forever interfaces at level 2
- **WHEN** a block with `level: 2` names a TOC that says `## Interface: 11509`, and another names one that says `## Interface: 16001`
- **THEN** the addon reads 11509 in the first run and 16001 in the second, and the JSON result carries that number

#### Scenario: Block without a level
- **WHEN** a block has no `level`
- **THEN** the addon reads interface 11507, `issecurevariable("CreateFrame")` is false, and `ct.py offline` prints the level warning

#### Scenario: Unknown level
- **WHEN** a block says `level: 11`
- **THEN** the load step fails with "offline level 11 is not supported" and no addon file runs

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

### Requirement: Runner hides globals the game does not give addons
While addon files and steps run, the runner SHALL remove `io`, `os`, `jit`, `ffi`, `require`, `package`, `loadfile` and `dofile` from the global table, and from level 5 also `debug` (neither client's census has a `debug` global), and SHALL put them back when the run ends, also when a step throws outside the entry's own error handling. Such a throw SHALL fail the run with the error text. A hook or test function SHALL see them all.

#### Scenario: No debug library at the strict levels
- **WHEN** an entry returns `debug == nil` in a level 5 run and in a level 4 run
- **THEN** it returns true at level 5 and false at level 4, and `debug` is the host's library again after both runs

#### Scenario: Guard and call
- **WHEN** addon code tests `io` as a guard and another entry calls `io.open`
- **THEN** the guard sees nil, the call fails with Lua's own message, and `io` is available again after the run

### Requirement: Runner reports globals the addon read as nil
The runner SHALL record the global names that code in the addon folder, outside any `Libs` or `Libraries` folder (any letter case), read as nil, and SHALL put the sorted list and the interface in its JSON result.

#### Scenario: Nil read in addon code
- **WHEN** an entry reads a global that the fake client lacks
- **THEN** `nilReads` holds that name

#### Scenario: Nil read in a library
- **WHEN** a file in `Libs` reads a missing global
- **THEN** `nilReads` does not hold that name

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

### Requirement: Make check scans CheckThat for Lua 5.1 differences and banned globals
`make check` SHALL run the scanner over every file the CheckThat TOC files load, libraries included, and SHALL fail when CheckThat code outside `Libs` reads `io`, `os`, `jit`, `ffi`, `require`, `package`, `loadfile` or `dofile` as a global.

#### Scenario: Banned global in addon code
- **WHEN** a CheckThat file reads `io` as a global
- **THEN** `make check` fails and names the file and the global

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

### Requirement: Groups load the addon fresh
An offline block MAY hold `groups` in place of `steps`. Each group SHALL start from a fresh load with the block's mocks and its own added over them, and with its own `savedVariables` or else the block's. Mock counts SHALL start at zero in each group. Each step result SHALL carry its group number, and `ct.py offline` SHALL name such a step `offline.G.N`. A block without groups SHALL keep the names `offline.N`.

#### Scenario: Opposite mocks
- **WHEN** two groups mock the same API with opposite values and each checks its own
- **THEN** both groups pass

#### Scenario: State does not cross groups
- **WHEN** the first group sets a flag through an entry and the second reads it
- **THEN** the second group reads no flag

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

### Requirement: CheckThat runs on both client surfaces
`make test` SHALL load CheckThat's Vanilla TOC under the Era surface and its Camelot TOC under the Forever surface, enable it, start and step through a plan and export it.

#### Scenario: Both clients
- **WHEN** `tests/test_clients.lua` runs
- **THEN** CheckThat loads and runs a plan under each surface, and `GetBuildInfo` gives that client's interface

### Requirement: Runner reads the addon's own recordings
At level 5 a block MAY name a `recordings` folder. The runner SHALL read `<folder>/<client>.json` for the client the TOC names, beside `tools/recordings/<client>.json`. A label in both SHALL take the addon's entry. A missing file in the folder SHALL add nothing. A file that cannot be read, or has a format other than 1, SHALL fail the load step with its path. A `recording` mock that matches neither file SHALL fail with both paths.

#### Scenario: A recording from the addon
- **WHEN** a level 5 block names a folder whose `era.json` records `GetSpellInfo(133)`, and mocks `GetSpellInfo` with `recording: GetSpellInfo(133)`
- **THEN** the mock answers the recorded values

#### Scenario: The addon's entry wins
- **WHEN** the addon's file and the bundled file both record `GetItemInfo(6948)` with different names
- **THEN** the mock answers the addon's name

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

#### Scenario: A cyclic table recurs against different expected tables
- **WHEN** a deep comparison reaches the same actual table with a distinct expected table
- **THEN** it SHALL compare each pair once by identity even if the expected tables share a custom equality method
- **AND** it SHALL report a differing field without crediting the failed check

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
- **THEN** Each process SHALL write its result apart from what the test file writes, which the command SHALL show under the file's lines. A test that runs longer than 300 seconds (or `CT_TEST_TIMEOUT`) with its load SHALL stop and fail with the reason in every mode, whatever the time of the whole file. On macOS and Linux at level 9 and up, the command MAY prepare one client per game version and run each test in its own copy in parallel across files while keeping report order and content equal to a fresh load per test, with `C_AddOns.LoadAddOn` adding loaded addons to the client's addon list; `-j 1` SHALL run one client after the other. With a prepared client, a test that crashes or runs too long SHALL keep its failure with the reason and SHALL NOT run again, also when an earlier test of the file changed state, and the other tests of the file SHALL still run. If the prepared-client runner itself hangs with no test starting or ending for the time limit plus 60 seconds, the command SHALL stop it with a message that names `CT_ZYGOTE=0`. A test that leaves state behind in the test file SHALL make that test and the rest of the file run in order in one process. A file whose state cannot be compared or that calls `math.randomseed` while loading SHALL run all its tests in order in one process with the prepared client. If a test file makes other tests when it loads again, the file SHALL fail with a message that says so. A file that opens files, starts processes, or uses `ffi`, `package.loaded`, the registry, or `debug.upvalue` functions (or keeps `io`, `os`, or `package` as a value, or uses a helper that does) SHALL NOT run in the prepared client; the command SHALL load it once and run its tests in order in one process with a new load of the addon for each test, as with `CT_ZYGOTE=0`, and if one test of such a file crashes or runs too long, the other tests of that file SHALL NOT run. `--timing` SHALL name the reason for files that start in order because their state cannot be compared, they call `math.randomseed` while loading, or they run outside the prepared client for the rules above. Random numbers SHALL start again for each load and for each test, unless the file calls `math.randomseed` while loading. `CT_ZYGOTE=0`, `--fail-fast`, and levels below 9 SHALL turn off the prepared client and MAY share one load for plain tests with equal options on macOS and Linux. Browser runs and the gap trace SHALL turn off the prepared client and load the addon for each test. `CT_FORK=1` SHALL share also in files whose state cannot be compared. `CT_FORK=0` and Windows SHALL load the addon for each test. The command MAY cache prepared client data and compiled addon files in `~/.cache/checkthat/bin-v1` (or under `XDG_CACHE_HOME`; `LOCALAPPDATA` on Windows; moved by `CT_CACHE_DIR`; turned off by `CT_CACHE=0`), stamped by its inputs so an edited file never reads an old entry, and SHALL remove default-folder entries older than 14 days. At level 9 and up, the 100-million script limit of `ct test` SHALL count Lua instructions of the addon and Blizzard UI code it calls without adding 20 per call, while still stopping scripts that never end. Nil reads of any file in the addon's `tests/` folder SHALL NOT be in the report, and `require` SHALL find files there.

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

### Requirement: Runner reports game calls that answered nothing
The runner SHALL record each call to a client stub that answers nothing made by code in the addon folder, libraries included, test and hooks files left out, a call whose caller is lost to a tail call included. Its result SHALL hold `emptyCalls`: one `{name, count, args}` per function, where `args` are the first call's plain arguments. A mocked function SHALL NOT be listed.

#### Scenario: The report is advisory
- **WHEN** `ct test` or `ct offline` runs an addon with empty calls and scan warnings
- **THEN** it prints both, most called first, and its counts and exit code do not change

#### Scenario: Counts and the first arguments
- **WHEN** addon code calls `GetCVar("minimapZoom")` twice and `C_Map.GetMapInfo` is mocked
- **THEN** `emptyCalls` holds GetCVar with count 2 and args `["minimapZoom"]`, and no C_Map.GetMapInfo

#### Scenario: Test code
- **WHEN** a hook function outside the addon calls `GetCVar("fromTest")`
- **THEN** that call is not counted

### Requirement: Recordings suggest the CTProbe lines for what answered nothing
`ct recordings --suggest FOLDER` SHALL run the addon's ct tests and print a `/ctp record <call>` line for each listed call CTProbe can record (a Get, Is, Has, Can, Num or Unit name, not on CTProbe's acting list, plain arguments, no `player` or `pet` unit), and a "left out" line with the reason for the rest. It SHALL write no file.

#### Scenario: Suggest
- **WHEN** `ct recordings --suggest` runs on an addon whose test answered nothing for `GetCVar("minimapZoom")` and `UnitLevel("player")`
- **THEN** it prints `/ctp record GetCVar("minimapZoom")` and a left-out line for UnitLevel that says to mock it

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

### Requirement: ct test runs the default level and a test may name another one
`ct test` SHALL run each test at the default level (`Runner.DEFAULT`, 11) unless its options hold `level` (a whole number from 7 to the newest, 11). For the tests whose options hold no `level`, the environment variable `CT_TEST_LEVEL` SHALL set the level, and the run SHALL name a level other than the default in a note and in the JSON output (`sharedLevel`). `verify-addon` SHALL ignore the variable. `ct.API` SHALL be 3. At level 8 and above `ctx.addonSent()` SHALL return the addon messages sent so far, each `{ prefix, message, chatType, target }`. At level 9 the option `state` SHALL set the starting character state, in the shape `ctx.character` takes, and the runner SHALL apply it again at each reload.

#### Scenario: A test keeps level 7
- **WHEN** a test file has a test with `{ level = 7 }`, one with `{ level = 8 }`, one without, and one with `{ level = 12 }`
- **THEN** the first runs at level 7, the second at level 8, the third at level 11, and the file fails with "level is a whole number from 7 to 11"

#### Scenario: CT_TEST_LEVEL keeps the other tests at an older level
- **WHEN** `CT_TEST_LEVEL` is 8 and a test file has a test with `{ level = 9 }` and one without
- **THEN** the first runs at level 9, the second at level 8, and the run prints a note that names level 8

### Requirement: Level 8 answers maps and spells from harvested data
At level 8 the fake client SHALL read `<client>-maps.json` and `<client>-spells.json` from `tools/recordings`, then from the block's `recordings` folder. Harvested maps SHALL replace the built-in map tree for the `C_Map` answers. Harvested spells SHALL answer the spell name, icon and info calls for their ids, and nothing for another id. `ct recordings` SHALL write the files from CTProbe's `/ctp harvest` data, keeping only names, types, parents, instances, world rectangles and icons.

#### Scenario: Harvested data in the addon's folder
- **WHEN** a level 8 block names a recordings folder with a maps file that holds Dun Morogh and a spells file that holds Fireball
- **THEN** `C_Map.GetMapInfo(1426).name` is "Dun Morogh", the built-in Stormwind City is gone, and `C_Spell.GetSpellName(133)` is "Fireball"

#### Scenario: No harvested data
- **WHEN** no harvested file is there
- **THEN** the built-in tree answers and `C_Spell.GetSpellName(133)` answers nothing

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

### Requirement: Level 10 always runs Blizzard's UI Lua
Level 10 SHALL run the pinned Blizzard UI code of the client on the first load and on every reload, in place of the level 9 models of that code. The tools SHALL find the code in the configured folder, the `build/` folder of a checkout or the download of `ct setup --ui-source`, and SHALL check its commit, build and files. When no folder holds the code, the run SHALL stop and show the setup command. A run whose load installs none of the code SHALL fail. Level 10 SHALL NOT use the packaged copies alone and SHALL NOT download the code. A test file whose tests all name level 9 or lower SHALL run without the code, and a copy found this way SHALL NOT change a level 9 result.

#### Scenario: The code is not set up
- **WHEN** a test that names no level runs and no folder holds the code
- **THEN** `ct test` exits 2, runs no test of that file and shows `ct setup --ui-source` for the client

#### Scenario: A changed or wrong copy
- **WHEN** the only copy has a changed file, or holds the other client's commit
- **THEN** the run stops and names the folder and the problem

#### Scenario: Only level 9 tests
- **WHEN** every test of a file has `{ level = 9 }` and the code is not set up
- **THEN** the tests run and pass as before

### Requirement: Level 11 waits for the server and counts more assumed answers
Level 11 SHALL be level 10 with the shared server on for each test and each plan block, also when the test names no `server` option. A test MAY set the `server` option for another delay. After the login, an assumed answer of a client function that Blizzard's code asks for SHALL go into `chosenDefaults` as `blizzard.<name>` and SHALL cap the confidence at PARTIAL when the addon or the test called that code. When a script, an event or a timer of a Blizzard window ran it, the answer SHALL go into `windowAnswers` and SHALL keep the score. The report SHALL say which replies follow server rules from documents and emulators. Levels 1 to 10 SHALL keep their results.

#### Scenario: An addon that does not wait for the reply
- **WHEN** an addon reads its money right after `BuyMerchantItem`, in the same test at level 10 and at level 11
- **THEN** the test passes at level 10 and fails at level 11

#### Scenario: Blizzard's code asks for an assumed answer
- **WHEN** a test calls a function of Blizzard's code that reads `UnitStat`
- **THEN** the client can score HIGH at level 10, and scores PARTIAL at level 11 with `blizzard.UnitStat` in `chosenDefaults`

#### Scenario: A Blizzard window asks by itself
- **WHEN** an event makes a frame of Blizzard's code read `UnitStat`
- **THEN** the client can score HIGH at level 11, with `blizzard.UnitStat` in `windowAnswers`

### Requirement: Level 10 builds the login screen from Blizzard's files
At level 10 the fake client SHALL build every frame of the addons that load at login from Blizzard's XML and Lua, in load order. Each global function, table and frame SHALL exist once, so a hook or a change of an addon reaches the calls that Blizzard's code makes. A recorded child that the login builds again SHALL leave its parent. A key that nothing set on a frame of the login SHALL read nil when the methods of its widget type are recorded. A guess that Blizzard's own code makes SHALL NOT count against the addon. A window that the login could not finish SHALL be a warning that names the place. Values that a logged-in client always has and nobody measured SHALL go to Blizzard's own code only. Levels 1 to 9 SHALL keep their frames.

#### Scenario: A hook on a Blizzard function
- **WHEN** an addon hooks `FCF_SelectDockFrame` and a test clicks a chat tab at level 10
- **THEN** the hook runs, because Blizzard's click handler calls the hooked function

#### Scenario: A window in an addon's flow
- **WHEN** a level 10 test opens the world map, sets a map and closes it
- **THEN** `OnShow`, `OnMapChanged` and `OnHide` run in that order with Blizzard's code

#### Scenario: A method that the game does not have
- **WHEN** an addon on Forever calls `ShoppingTooltip1:GetItem()` at level 10
- **THEN** the call fails, because only the main tooltip has that method there

### Requirement: Level 9 names what it cannot check
When addon or test code at level 9 uses a function or window that `tools/clients/level10-needs.json` lists for the client, and Blizzard's UI code is not loaded, the report SHALL name it under "not checked: needs level 10" with the difference, and the JSON output SHALL list it in `needsLevel10`. The note SHALL NOT change an answer, a result, a confidence score or an exit code. `make ui-source` SHALL fail when the list no longer matches the proven differences.

#### Scenario: A pool at level 9
- **WHEN** a level 9 test calls `CreateFramePool` without Blizzard's UI code
- **THEN** the test passes as before, and the report says that `CreateFramePool` needs level 10

#### Scenario: With the code
- **WHEN** the same test runs with Blizzard's UI code or at level 10
- **THEN** the report has no such line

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

### Requirement: Forever fake client models secret values and C_Secrets
On `forever-camelot` at offline level 9, `C_Secrets.HasSecretRestrictions()` SHALL return `true`, and `UnitHealth`/`UnitPower` SHALL return secret-value proxies that satisfy `issecretvalue(v) == true` and raise on tainted comparisons or arithmetic.

#### Scenario: Forever UnitHealth returns a secret proxy
- **WHEN** addon code calls `UnitHealth("player")` on `forever-camelot` at level 9
- **THEN** `issecretvalue` returns `true` and comparing it to a number raises an error

### Requirement: Adapter and Evidence guard all return positions and check IsVisible
`Adapter.lua` SHALL check every return position (`2..n`) with `secret()`. `Evidence.lua` SHALL guard `global-value` and `frame-shown` with `secret()`, and `frame-shown` SHALL check `IsVisible()` (falling back to `IsShown()` only when `IsVisible` is absent).

#### Scenario: Hidden parent hides child in frame-shown
- **WHEN** a child frame has `IsShown() == true` but its parent is hidden so `IsVisible() == false`
- **THEN** the `frame-shown` probe evaluates to `false`

### Requirement: ctx.slash aligns with SlashCmdList metatable proxy
`ctx.slash` in `tools/entry_runner.lua` SHALL look up slash handlers through `SlashCmdList` including metatable `__index` entries, matching `Adapter.SlashOwner`.

#### Scenario: Slash handler behind metatable proxy
- **WHEN** a slash command is resolved via `SlashCmdList`'s metatable `__index`
- **THEN** `ctx.slash` invokes the handler cleanly

### Requirement: Harness restores post-stubClient snapshots and scopes jit.flush
`tests/harness.lua` SHALL support restoring a pre-initialized post-`stubClient` snapshot per `(client, level)` while preserving real `_G` iteration and `issecurevariable`, and `H.budgeted` SHALL scope `jit.flush()` to avoid flushing unrelated compiled traces unnecessarily.

#### Scenario: Snapshot restore preserves isolation
- **WHEN** two tests run back-to-back using snapshot restore
- **THEN** global mutations from the first test are absent in the second test

### Requirement: ct test supports --watch mode
`ct test --watch` SHALL monitor the addon and test files for changes and re-run the test suite automatically on save.

#### Scenario: Watch flag accepted by ct test
- **WHEN** `ct test --watch` is invoked with `--once` (or interrupted)
- **THEN** it runs the test suite and reports pass/fail status

### Requirement: Initialize panel controls at level 9
The level 9 simulator SHALL initialize disabled panel button textures and the panel scrollbar state on both supported clients.

#### Scenario: Disabled panel button
- **WHEN** the loader runs on a disabled button
- **THEN** the three panel textures show the disabled state

#### Scenario: Panel scroll frame
- **WHEN** the scroll frame template loads
- **THEN** the slider bounds, value and offset start at zero and both arrows are disabled

#### Scenario: Named scrollbar
- **WHEN** only the named scrollbar is available and the frame requests a hideable bar and no thumb
- **THEN** the bar, arrows and thumb are hidden

### Requirement: Conserve inventory during automatic bag placement

At level 9 the simulator SHALL move an entire picked-up stack to a free destination, notify each affected bag once and reject stale cursor operations.

#### Scenario: An addon watches a cross-bag transfer
- **WHEN** a picked-up stack goes to another bag with a free slot
- **THEN** both bag listeners see the source empty and the destination holding the original stack

#### Scenario: An operation loses its source
- **WHEN** the source item ID changes before placement or the cursor changes before queued deletion
- **THEN** the stale operation leaves inventory and the current cursor unchanged

### Requirement: Deliver explicit cast outcomes

At level 9 the character model SHALL accept a separate castResult transition for a stored non-channel cast. It SHALL deliver only the chosen outcome with the original IDs, then stop the cast. An ordinary clear SHALL retain its previous stop-only behavior.

#### Scenario: Interrupt a cast
- **WHEN** a test supplies an interrupted outcome and interrupter GUID
- **THEN** the listener receives interruption with the GUID before the optional bar ID and no success or failure

#### Scenario: A stale result arrives
- **WHEN** the supplied cast ID differs from the stored ID
- **THEN** the transition fails without changing the cast or firing an outcome

### Requirement: Model shared color operations

Level 9 SHALL convert normalized RGB, HSV and HSL components and preserve alpha for GetHSL. Text color markup SHALL use the opaque RGB code. CTProbe SHALL include fixed conversion inputs in its read-only fixture list.

#### Scenario: An achromatic input
- **WHEN** an addon converts identical red, green and blue components to HSV
- **THEN** the hue is −1 and saturation is zero

#### Scenario: A transparent color
- **WHEN** a color has alpha 0.2
- **THEN** GetHSL preserves 0.2 and text markup uses opaque alpha

### Requirement: Keep quest reads consistent with character state
Level 9 SHALL distinguish quest IDs from log indices, preserve selection across removal of earlier entries and notify watch listeners on changes only.

#### Scenario: An explicit ID equals another quest's index
- **WHEN** the selected log index equals the ID supplied to a reward call for another quest
- **THEN** the explicit ID controls the result and the selection stays unchanged

#### Scenario: An invalid reward choice
- **WHEN** a quest offers two choices and a test selects the third
- **THEN** the quest and character money stay unchanged

### Requirement: Fail on missing simulator code
The harness SHALL report the original loader error if a required simulator module cannot load.

#### Scenario: Lua rejects a character model
- **WHEN** the compiler rejects a required module
- **THEN** startup stops with its diagnostic before any test can rely on a missing model

### Requirement: Apply quest rewards together
The simulator SHALL verify space for fixed and chosen rewards before crediting items, XP and money or completing the quest. Explicit item stack limits and recorded limits SHALL guide placement. Missing stack limits SHALL remain supported.

#### Scenario: A partial stack fits but another item does not
- **WHEN** the complete payout cannot fit in ordinary bags
- **THEN** the simulator signals an inventory error and leaves the active quest, money, XP and inventory unchanged

#### Scenario: Multiple delayed requests target the same quest
- **WHEN** two requests for one active quest settle
- **THEN** the character receives the payout once and callbacks see the committed state

### Requirement: Preserve transaction state before addon startup
Same-character reloads SHALL restore quest state, XP, level, money and bags before the addon runs.

#### Scenario: Reload a completed quest
- **WHEN** an addon queries the character at login after a payout
- **THEN** it observes the updated balances and cannot collect the same completed quest again

### Requirement: Standalone API coverage regression check
Pull request CI SHALL compare both standalone client inventories to the base revision by category and name.
The check SHALL fail for an absent result, unclassified current answer, removed API or rank loss.
Ranks descend from modeled or measured to defaulted, stub and missing.

#### Scenario: Equal totals conceal a loss
- **WHEN** one method becomes modeled and a different model becomes a stub
- **THEN** the check fails and identifies the lost model

#### Scenario: Non-callable global
- **WHEN** a table replaces a global function
- **THEN** the function is classified as missing

### Requirement: Item tooltip processor callbacks
The simulator SHALL dispatch matching Forever item and line callbacks in client order, with all-type handlers before specific handlers. Era SHALL keep its item script path.

#### Scenario: Consumed line
- **WHEN** a pre-call consumes a fixture line
- **THEN** the simulator omits the line and its post-calls and processes subsequent lines

#### Scenario: Consumed tooltip
- **WHEN** a tooltip pre-call returns true
- **THEN** no further item or line callbacks run for that invocation

### Requirement: Era player cast fallbacks
The simulator SHALL expose the census player casting and channeling fallback functions on Era and delegate to the corresponding player unit functions.

#### Scenario: Player stops while another unit casts
- **WHEN** the player cast ends while a target is casting
- **THEN** the fallback functions report the same results as the player queries and ignore the target

### Requirement: Auction messages and menu callbacks
The level 9 simulator SHALL format auction notices with client strings and preserve callback order and owner checks for menu tooltips.

#### Scenario: Another owner takes the tooltip
- **WHEN** a callback transfers ownership and the former owner requests a hide through HideTooltipEx
- **THEN** the tooltip remains visible

#### Scenario: Localized auction sale
- **WHEN** an addon formats a sold notice with an item link
- **THEN** the current client format string receives the link unchanged

### Requirement: Tooltip cleanup and reuse
The level 9 simulator SHALL release inserted frames and money rows before addon clear hooks and clear client-specific comparison and bar state on hide.

#### Scenario: Money frame reuse
- **WHEN** a tooltip clears two rows and then displays money again
- **THEN** the first named row is reused and the second stays hidden

#### Scenario: Inserted frames
- **WHEN** a tooltip clears its inserted frames
- **THEN** both clients hide them and Era also detaches them

### Requirement: Settings writes and callback delivery
Level 9 SHALL preserve saved false values, expose pending Apply changes and notify registered callback owners even on equal writes.

#### Scenario: Pending false
- **WHEN** a true setting receives a pending false value
- **THEN** the getter returns false and the saved table retains true until commit

### Requirement: World map provider events and pins
Level 9 SHALL forward subscribed events to providers, place declared pins from their normalized positions and record successfully dispatched addon provider handlers in scenario evidence.

#### Scenario: Shared event
- **WHEN** one provider explicitly unregisters before removal
- **THEN** the other registered provider still receives the event

#### Scenario: Test-only provider
- **WHEN** only a test helper receives a map event
- **THEN** it cannot satisfy an addon event requirement

#### Scenario: Pin template
- **WHEN** an XML template supplies the map pin mixin and the canvas has dimensions
- **THEN** normalized coordinates produce scale-adjusted offsets from the top left

### Requirement: Current slot queries

The level 9 simulator SHALL resolve supported action text and use counts, inventory location data and vendor item and cost queries from the current character state on each client.

#### Scenario: A vendor offers an item with multiple costs

- **WHEN** an addon reads the cost count and selects the second cost
- **THEN** the count includes both entries and the returned texture, quantity, link and currency name belong to the second entry

#### Scenario: A slot changes

- **WHEN** a populated bag or action slot is replaced or emptied
- **THEN** subsequent queries reflect the new contents without returning data from the previous slot

### Requirement: Character queries follow the current selection

The level 9 simulator SHALL resolve supported profession, quest, inventory and social queries from the current fixture on clients that expose them.

#### Scenario: Recipe list changes

- **WHEN** a filter hides a selected recipe
- **THEN** visible row queries describe the filtered list and the old index cannot select another recipe

#### Scenario: Character data changes

- **WHEN** a character fixture replaces roster, bag or quest data
- **THEN** subsequent lookups use the replacement data

### Requirement: Current equipment and match queries

The level 9 simulator SHALL answer supported equipment, item, action bar and match queries from the configured state for each available API.

#### Scenario: Two saved slots require the same item

- **WHEN** the only matching item is in a bag
- **THEN** the set reports one item in inventory and one missing, with one corresponding bag location

#### Scenario: A save ignores an equipped slot

- **WHEN** a slot is ignored for a save and the pending mask is later cleared
- **THEN** the saved set still ignores that slot

### Requirement: Stateful timeline and group activities

The level 9 simulator SHALL resolve supported timeline, chat, party and challenge calls from current session state.

#### Scenario: An addon retains a script event timer

- **WHEN** the script pauses an event, advances the virtual clock and resumes it
- **THEN** the retained timer excludes the paused time and advances again after resume

#### Scenario: An event list has a limit

- **WHEN** the addon requests the first visible nonterminal event
- **THEN** filtering precedes sorting by remaining time and applying the count limit

### Requirement: Current character progression and activity data

The level 9 simulator SHALL resolve supported reputation, currency, pet, spell and group finder queries from the active fixture on each client.

#### Scenario: A header above the watched faction collapses

- **WHEN** the visible list moves a watched faction to a new index
- **THEN** the watched ID stays unchanged and the new visible index reports the watch

#### Scenario: A currency section is hidden

- **WHEN** the currency list hides a tracked currency
- **THEN** its ID and backpack queries still return the tracked currency

### Requirement: Current activities and atomic transfers

The level 9 simulator SHALL resolve supported mail, loot, map, talent and garrison APIs from current state and preserve items when bag placement fails.

#### Scenario: No room for an attachment or loot

- **WHEN** only part of an item stack fits
- **THEN** the source, destination and cash balance remain unchanged

#### Scenario: Delayed inbox claim

- **WHEN** a different message replaces the original before a pending claim settles
- **THEN** the pending operation cannot claim the replacement

#### Scenario: Reload after collection

- **WHEN** the same character reloads after collecting mail and loot
- **THEN** the credited items and cash persist and the claimed rewards remain unavailable

### Requirement: Fixture-backed auction and activity queries

The level 9 client SHALL resolve supported item, auction, damage, encounter, scenario and widget queries from the active fixture.

#### Scenario: Auction query completion

- **WHEN** an accepted auction request completes on a simulated frame
- **THEN** its event handler can read the matching results and the request throttle clears

#### Scenario: Fixture replacement

- **WHEN** a test replaces an activity snapshot
- **THEN** queries no longer expose records unique to the previous snapshot

### Requirement: Character identity across view changes

The level 9 simulator SHALL keep supported quest, profession, bank and unit views consistent with the current character fixture.

#### Scenario: Collapsed quest category

- **WHEN** a player collapses a header before a selected quest
- **THEN** the visible row changes but the selected quest and any pending abandonment retain their original identity

### Requirement: Widget and interaction query state

Level 9 SHALL read supported widget, group, chat and spell queries from active state.

#### Scenario: Cooldown units

- **WHEN** an addon sets a cooldown in seconds
- **THEN** the cooldown time query returns the start and duration in milliseconds

#### Scenario: Event registration changes

- **WHEN** a frame removes an explicit registration
- **THEN** the explicit registration query no longer lists that frame for the event

### Requirement: Current player records

The level 9 client SHALL resolve supported player profile, achievement, title, merchant, mount, rune and attribute queries from current fixture data.

#### Scenario: Independent raid profiles

- **WHEN** an addon changes an option or saves a position for a named profile
- **THEN** the other profiles retain their own options and positions

#### Scenario: Category counts and tracking

- **WHEN** a character has achievements in multiple categories
- **THEN** each category counts only its entries and tracking a record twice keeps a single watch

### Requirement: Activity views and calendar time

The level 9 simulator SHALL resolve supported calendar, PvP, social and encounter queries against current fixtures and virtual time.

#### Scenario: Relative calendar navigation

- **WHEN** an addon moves the displayed month across a year boundary
- **THEN** event and holiday queries resolve the same date and index without modifying the stored event

#### Scenario: Weekly boundary

- **WHEN** virtual time reaches the configured weekly reset
- **THEN** the reset start changes and the countdown begins a new week

### Requirement: Offline dependency and interaction state

The level 9 client SHALL resolve dependency queries from the client-specific TOC, and supported travel, equipment and input queries from current simulated state.

#### Scenario: Inspect a dormant addon

- **WHEN** an addon reads another addon's dependencies before loading it
- **THEN** the dependency names are returned in declared order without running addon code or firing ADDON_LOADED

#### Scenario: Failed dependency

- **WHEN** a dependency raises an error during its load
- **THEN** its error state remains queryable separately from the parent addon's state

### Requirement: Offline dialog, item and audio state

Level 9 SHALL use current fixtures for supported dialog, item, tooltip, sound and registered setting queries.

#### Scenario: Sound stopped by handle

- **WHEN** a caller stops one of two active handles
- **THEN** the matching handle stops playing and the other remains active

#### Scenario: Inspect an item

- **WHEN** a supported tooltip setter reads an occupied inventory slot
- **THEN** the displayed item matches the current occupant

#### Scenario: Register a setting

- **WHEN** an addon writes a registered setting
- **THEN** the registered default remains separate from the current value

#### Scenario: Hide a skill group

- **WHEN** the caller collapses a header before the selected skill
- **THEN** visible indices change while selection follows the same skill

### Requirement: Offline client records and panel state

Level 9 SHALL resolve supported client, progression, storage and panel queries from current simulated state.

#### Scenario: Unit disappears

- **WHEN** the only visible unit with a given creature family is removed
- **THEN** the family disappears from the simulated catalog unless a fixture also defines it

#### Scenario: Repeated storage sort

- **WHEN** an addon repeats the same sort without intervening changes
- **THEN** items remain in stable positions without loss or duplication

#### Scenario: Inspect a client record

- **WHEN** an addon modifies a returned expansion display record
- **THEN** later lookups retain the original fixture data

### Requirement: Stateful offline user interface controls

Level 9 SHALL use the current UI, collection, social and combat records when resolving supported gameplay controls.

#### Scenario: Layout removal

- **WHEN** the caller reports deletion after saving the updated layout list
- **THEN** no second layout is removed

#### Scenario: Notification consumption

- **WHEN** an addon retrieves the current toast twice
- **THEN** both reads describe the same toast until the caller removes it

#### Scenario: Active cooldown record

- **WHEN** a fixture supplies a cooldown ID with a measured empty idle answer
- **THEN** that ID uses the explicit record until the fixture is cleared

#### Scenario: Restore idle location evidence

- **WHEN** a caller clears explicit indoor or outdoor state
- **THEN** recorded answers are available again with the original template matching rules

### Requirement: Offline restrictions and client helper state

Level 9 SHALL preserve the observable state of supported restriction, widget, text and gameplay calls across repeated operations.

#### Scenario: Scrub wrapped values

- **WHEN** the caller scrubs a mixture of secret and public values
- **THEN** secret arguments become nil without losing trailing positions or public false values

#### Scenario: Set a forbidden aspect more than once

- **WHEN** a frame receives the same aspect repeatedly
- **THEN** its forbidden mask remains unchanged after the first addition

#### Scenario: Reset abbreviated number format

- **WHEN** an addon clears the formatter and then resets its breakpoints
- **THEN** the default rules return without changing an earlier copy

### Requirement: Offline runtime and display boundaries

Level 9 SHALL resolve supported console, display, localization and UI operations from current simulator state and SHALL keep unsupported script execution visible.

#### Scenario: Set a console variable

- **WHEN** a console command changes a known variable
- **THEN** an addon reading that variable sees the new value

#### Scenario: Missing display data

- **WHEN** a request for a coin icon lacks a matching tier
- **THEN** the report records a defaulted call

#### Scenario: Script text

- **WHEN** an addon calls RunScript with text
- **THEN** the simulator reports the unsupported call without executing the text

### Requirement: Widget queries reflect independent state across client families

At level 9 the runner SHALL use per-object state for supported frame controls, tooltip records, model geometry, animation and text queries on clients exposing those methods.

#### Scenario: Layer state belongs to one frame

- **WHEN** an addon disables one draw layer on one frame
- **THEN** that layer reports disabled there and stays enabled on an untouched frame

#### Scenario: Copy a tooltip

- **WHEN** a tooltip copies another tooltip and the original changes
- **THEN** the copy keeps its own contents

### Requirement: Client collection and calendar snapshots

Level 9 SHALL keep direct collection identities independent of filtered positions, calendar changes local to the run and pet action selection separate from round outcomes.

#### Scenario: Select a new front pet

- **WHEN** a valid pet switch is selected in a battle snapshot
- **THEN** the selected action records the new index and the active index still reflects the supplied snapshot

#### Scenario: End the battle

- **WHEN** the fixture clears the active battle
- **THEN** team state clears and ability definitions remain available

### Requirement: Social discovery and membership state

At level 9 the runner SHALL model club, voice and group search transitions using local records and preserve club identity across discovery and subscription queries.

#### Scenario: Accept a club invitation

- **WHEN** a player with a pending request receives and accepts an invitation in the fixture
- **THEN** club queries see one subscription and the invitation leaves the invitation list

#### Scenario: Evict a downloaded page

- **WHEN** an unfocused message page is flushed and requested again
- **THEN** the history can supply the same message identity

### Requirement: Appearance records and previews

At level 9 the runner SHALL preserve source identity across equipment and wardrobe views, separate preview choices from committed choices and keep appearance changes local to the simulated client.

#### Scenario: Preview an eligible choice

- **WHEN** a player previews a barber choice and clears the preview
- **THEN** the saved choice and balance remain unchanged

#### Scenario: Insufficient funds

- **WHEN** a selection costs more than the character holds
- **THEN** applying it fails and cancellation restores the last committed choice

### Requirement: Offline commerce requests and order transitions

Level 9 SHALL keep ordinary crafting separate from claimed orders, use local auction and tooltip records and honor cancellation of order query callbacks.

#### Scenario: Cancel a pending order request

- **WHEN** the caller cancels the callback before the next advance
- **THEN** the canceled response does not publish a new page or invoke the callback

#### Scenario: Craft a different recipe

- **WHEN** the character tries a recipe that differs from the claimed order
- **THEN** the order remains unfulfilled and available for the correct recipe

### Requirement: Shared player and group records

At level 9 the runner SHALL answer supported player, friend, party, guild and PvP queries from the current fixture and preserve measured idle responses.

#### Scenario: Selection survives removal of an earlier friend
- **WHEN** a test selects the second friend and removes the first
- **THEN** the selected index follows the remaining friend

#### Scenario: Repeated Who searches
- **WHEN** a test filters and sorts Who results and sends another query
- **THEN** the next search uses the original directory

#### Scenario: Group permissions
- **WHEN** a fixture supplies guild ranks, party leadership and battlefield eligibility
- **THEN** supported permission queries use those records without contacting the server

### Requirement: Progression and collection queries

At level 9 the runner SHALL resolve supported currency, collection, quest and spell queries from fixture records on each client.

#### Scenario: Failed transfer
- **WHEN** a currency transfer exceeds the available balance or destination cap
- **THEN** neither balance changes and no transaction is added

#### Scenario: Filtered collection
- **WHEN** a test hides an owned toy from the visible list
- **THEN** a direct lookup still reports ownership

#### Scenario: Indexed progression views
- **WHEN** a fixture supplies quest log entries or spell book slots
- **THEN** supported indexed queries use the matching view and direct queries retain their IDs

### Requirement: Client settings and UI state

The level 9 runner SHALL read game rules, gamepad configurations, trait edits, UI widgets and communication data from the corresponding client fixtures.

#### Scenario: Decimal rule values
- **WHEN** a fixture sets a game rule to 75 and requests two decimal places
- **THEN** the numeric query returns 0.75

#### Scenario: Pending changes
- **WHEN** a gamepad configuration or trait purchase is staged
- **THEN** active state remains separate until application or commit

#### Scenario: Scoped records
- **WHEN** a test queries a widget visualization or a game account
- **THEN** the answer uses the matching type and identifier

### Requirement: Spectator, garrison and popup state

The level 9 runner SHALL resolve spectator queries from the selected match, keep garrison assignments consistent and isolate optional unit popup source from existing models.

#### Scenario: Match changes
- **WHEN** a fixture selects a different match
- **THEN** player lookups use that match's roster

#### Scenario: Reserved follower
- **WHEN** a follower is assigned to a mission
- **THEN** an incompatible building assignment is rejected

#### Scenario: Unit popup extension without a base
- **WHEN** a client popup file tries to extend a missing shared definition at load time
- **THEN** the existing census table remains unchanged

### Requirement: Comparable client inventories and shared housing and season state

The level 9 runner SHALL keep housing transitions and challenge records consistent. Inventory comparison SHALL distinguish build and type limitations.

#### Scenario: Different client builds
- **WHEN** a recorded build differs from the simulated build
- **THEN** the comparison reports zero verified calls

#### Scenario: Leaving the interior
- **WHEN** a player leaves the house during layout editing
- **THEN** room selection clears and exterior mode uses the new plot location

#### Scenario: Prior season history
- **WHEN** a completed run belongs to another season
- **THEN** it cannot replace the current weekly best

### Requirement: Catalog, delve, soulbind and weekly reward state

Level 9 SHALL resolve supported catalog, delve, soulbind and weekly reward calls from isolated fixture state.

#### Scenario: Pending purchase
- **WHEN** a supported product purchase is requested
- **THEN** it stays local and cannot authorize payment

#### Scenario: Contextual preview
- **WHEN** an item has distinct delve preview contexts
- **THEN** each query selects its own variant

#### Scenario: Pending conduit
- **WHEN** a conduit change is staged
- **THEN** installed data remains separate until commit

#### Scenario: Read-only chest
- **WHEN** the player opens a preview without a chest interaction
- **THEN** a claim cannot consume the available reward

### Requirement: Progression items, service requests and speech settings

Level 9 SHALL isolate progression and character service changes from live accounts and use client-specific combat audio categories.

#### Scenario: Selected item
- **WHEN** a fixture selects an eligible power
- **THEN** its progression state belongs to the selected item

#### Scenario: Local service
- **WHEN** a simulated transfer request succeeds
- **THEN** only fixture stock changes

#### Scenario: Unsupported category
- **WHEN** a combat audio setting targets a category beyond the recorded range
- **THEN** the setter rejects the change

### Requirement: Combat history, party fixtures and reusable local source

Level 9 SHALL preserve injected combat history, resolve party queries from the current fixture and isolate optional source execution between runs.

#### Scenario: Consecutive entries
- **WHEN** two unfiltered combat payloads arrive in one simulated frame
- **THEN** both remain in history with their original tuple lengths

#### Scenario: Pending party request
- **WHEN** a fixture requires a party vote
- **THEN** the session cannot assume acceptance before the simulated response

#### Scenario: Cached local scripts
- **WHEN** two sandboxes use the same source index
- **THEN** compiled files can be reused without sharing the first run's globals or private addon state

### Requirement: Item changes, binding contexts, maps and optional UI sources

Level 9 SHALL use shared fixture state for supported item, action and map calls and respect client restrictions in UI source manifests.

#### Scenario: Socket cancellation
- **WHEN** a socket proposal closes before confirmation
- **THEN** the proposed gem remains in inventory

#### Scenario: Binding context
- **WHEN** an active context overrides a default key
- **THEN** the active binding takes precedence

#### Scenario: Map selection
- **WHEN** a fixture supplies different map metadata for two maps
- **THEN** queries resolve the requested map

#### Scenario: Inapplicable cooldown viewer
- **WHEN** the manifest excludes the active game type
- **THEN** the loader skips its files

### Requirement: Storage, professions, social views and addon privacy

Level 9 SHALL isolate local storage, profession and social state and honor addon table access restrictions.

#### Scenario: Inaccessible namespace
- **WHEN** a dependency queries an addon before its first chunk starts or the target has no opt-in
- **THEN** the addon table remains unavailable

#### Scenario: Reload
- **WHEN** the client reloads after saving addon preferences
- **THEN** saved preferences remain and addon namespaces are recreated

#### Scenario: Social report
- **WHEN** an addon attempts to submit a report
- **THEN** the simulator raises an error without sending anything

#### Scenario: Insufficient refund space
- **WHEN** a local refund needs more bag space than is available
- **THEN** the item stays in inventory

### Requirement: Panel failures and selection state

Level 9 SHALL report addon calls to failed local UI panel functions separately from successful empty returns and respect the selected store, encounter and appearance records.

#### Scenario: Panel function fails
- **WHEN** a late UI function invoked by an addon throws
- **THEN** the runner retains the zero-return fallback, records a UI source failure without arguments or error text, and prevents HIGH confidence

#### Scenario: Successful empty call
- **WHEN** a panel function successfully returns no values
- **THEN** it produces no failure evidence

#### Scenario: Failed local source needs investigation
- **WHEN** a recording suggestion or drift capture uses a failed UI source call
- **THEN** no player command is generated for that failure

#### Scenario: Loot record
- **WHEN** a loot record ID differs from the item ID
- **THEN** the journal preserves their distinct identities

### Requirement: Market, choice, graphics and navigation fixtures

Level 9 SHALL scope market and choice requests to simulated state, preserve recorded atlas data and isolate local UI imports.

#### Scenario: An import is retained by another addon
- **WHEN** a second addon calls a saved importer with its own module of the same name
- **THEN** the importer still resolves the first addon's export

#### Scenario: A local export failed
- **WHEN** a source file failed to load
- **THEN** its failed result cannot be imported as a module

#### Scenario: Atlas size conflict
- **WHEN** a fixture and a recording describe different dimensions for the same atlas
- **THEN** the recorded dimensions take precedence

#### Scenario: Quest response
- **WHEN** a quest choice query slot differs from its response ID
- **THEN** the response uses the ID

### Requirement: Packaged UI helper behavior
Level 9 SHALL model chat subscriptions, quest selection, button state and common numeric and texture helpers without an external UI checkout.

#### Scenario: A chat window closes
- **WHEN** an addon closes a docked window
- **THEN** the window leaves the dock and its subscriptions clear

#### Scenario: Quest selection changes
- **WHEN** an addon closes Forever quest details
- **THEN** the log retains the selection

#### Scenario: A modified button has a unit
- **WHEN** an addon queries its modified unit
- **THEN** the fixture resolves attributes without performing an action

#### Scenario: An addon rounds a negative half
- **WHEN** an addon rounds -1.25 to one decimal place
- **THEN** both clients return -1.3

### Requirement: Virtual lists and widget state
Level 9 SHALL model tree and range providers, item buttons, region math and frame script dispatch without a UI checkout.

#### Scenario: A branch collapses
- **WHEN** an addon excludes collapsed descendants from a query
- **THEN** the parent remains visible and full traversal retains its children

#### Scenario: An item button has a lowercase icon
- **WHEN** an addon sets its texture
- **THEN** the actual icon receives the texture before a guessed child can hide it

### Requirement: Idle result calibration
Level 9 SHALL distinguish empty returns, nil positions and typed state when comparing the current censuses with CTProbe.

#### Scenario: No PvP achievement
- **WHEN** the Forever fixture has no season reward achievement
- **THEN** its reward achievement query returns zero results

#### Scenario: Different quest capacities
- **WHEN** the default fixture queries total and accepted quest limits
- **THEN** it receives 25 and 20 on Era and 175 and 40 on Forever

### Requirement: Idle inventory regression evidence
The offline inventory tests SHALL compare each query on each captured build with its reviewed result class and retain return counts and primitive types.

#### Scenario: A matched result becomes an assumed default
- **WHEN** the offline simulator returns the same primitive through a default
- **THEN** the query no longer counts as a verified match and the regression test identifies the change

#### Scenario: An observed method is missing on both sides
- **WHEN** the query is absent from a client and the corresponding simulated build
- **THEN** its absence is checked separately from matched results

### Requirement: Calibrated idle state
Level 9 SHALL model widget sets, variable readiness, chat restrictions, wardrobe capacity and macro queries using the corresponding client data and explicit fixture state.

#### Scenario: A callback waits for variables
- **WHEN** saved variables load during a simulated login
- **THEN** queued callbacks run once before player login

#### Scenario: A restricted send
- **WHEN** an addon sends a message on a restricted realm
- **THEN** the simulated sent list remains unchanged

#### Scenario: A character macro stays in place
- **WHEN** an account macro is removed
- **THEN** the character macro retains its name and icon at its character index

### Requirement: Level 9 state across mail, talents, factions and tracking
Level 9 SHALL resolve mail commands, specialization queries, reputation filters and navigation from their corresponding simulated state.

#### Scenario: A delayed inbox claim loses its original row
- **WHEN** the mailbox changes before completion
- **THEN** the old claim cannot transfer money or items from the replacement

#### Scenario: A bag cannot hold a mail attachment
- **WHEN** a simulated attachment claim fails for lack of space
- **THEN** the attachment remains in the inbox and the failure event identifies the item

#### Scenario: Specialization data is initialized
- **WHEN** the character cannot use the talent UI
- **THEN** the readiness query remains independent of UI eligibility

#### Scenario: Reputation visibility changes
- **WHEN** a filter hides a faction
- **THEN** selection and watching stay associated with the original faction

#### Scenario: A destination is selected
- **WHEN** the selected navigation target changes
- **THEN** other tracked content remains in the tracking list

### Requirement: Level 9 availability and widget state
Level 9 SHALL distinguish feature availability from fixture contents and classify widget actions that only record calls as defaulted.

#### Scenario: A feature is unavailable
- **WHEN** equipment sets exist but their use is disabled
- **THEN** using a set fails without changing equipment

#### Scenario: A scheduled event request completes
- **WHEN** Forever receives an empty scheduled list
- **THEN** the simulator distinguishes the empty response from missing data

#### Scenario: Visible bars change
- **WHEN** a debug bar hides and anchors update
- **THEN** the UI offset reflects the remaining visible bars and notch preference in both source modes

#### Scenario: A widget records an action
- **WHEN** a widget records a camera action without changing camera behavior
- **THEN** coverage reports a default even if the addon can inspect the call history

### Requirement: Interactive widget actions at level 9
Level 9 SHALL expose observable widget changes for history navigation, registered mouse phases, animation cancellation and texture transforms.

#### Scenario: A focused edit box recalls bounded history
- **WHEN** a test adds more lines than the XML or runtime capacity and navigates up
- **THEN** only the retained lines are available and clearing history preserves capacity

#### Scenario: A button passes a click through
- **WHEN** the test explicitly clicks a button using a pass-through mouse button
- **THEN** the target receives no mouse or click callbacks

#### Scenario: A frame stops pending animation
- **WHEN** the owner stops an active or paused animation group
- **THEN** advancing time cannot deliver its pending finish

#### Scenario: A frame rotates textures
- **WHEN** a frame rotates direct texture regions
- **THEN** their rotation and pivot change without rotating labels or child frames

### Requirement: Social queries and offer state
Level 9 SHALL resolve trade, achievement, ping and mentorship queries using the client surface and configured state.

#### Scenario: A trade offer changes
- **WHEN** an offered bag slot holds a different item at acceptance
- **THEN** the simulator removes the stale offer without accepting or transferring the replacement

#### Scenario: A comparison is cleared
- **WHEN** the selected unit is cleared before its inspection response
- **THEN** no ready event is delivered for that request

#### Scenario: A ping setting is disabled
- **WHEN** the realm supports pings and the user disables them
- **THEN** the realm query remains enabled and a macro ping reports the settings error

#### Scenario: A tooltip requests a unit aura
- **WHEN** an indexed tooltip receives a unit, index and filter
- **THEN** the selected aura supplies the tooltip text and an absent aura supplies no lines

### Requirement: Flyout, pet and world state at level 9
Level 9 SHALL share spell overrides across flyout surfaces and resolve stable actions, summon replies and map queries against the current simulated state.

#### Scenario: A count is known without catalog IDs
- **WHEN** the Forever idle fixture has no flyout records
- **THEN** the count reflects the capture and individual IDs remain unknown

#### Scenario: An occupied stable slot becomes empty
- **WHEN** an allowed abandonment removes the picked pet
- **THEN** the slot remains unlocked and the cursor clears

#### Scenario: An invasion expires
- **WHEN** the clock reaches the supplied expiry
- **THEN** the pin and remaining time no longer appear in map queries

#### Scenario: A summon reply is recorded
- **WHEN** the player accepts or declines a pending summon
- **THEN** the prompt closes and a second answer cannot replace the recorded status

### Requirement: Channel display and feature availability at level 9
Level 9 SHALL separate active chat membership from display rows and distinguish user access from client feature availability.

#### Scenario: A header precedes General
- **WHEN** the joined General channel is displayed after a header
- **THEN** the roster uses the display index and the fourth display result identifies the local channel

#### Scenario: An idle measurement exists
- **WHEN** a measured display count answers the call without a channel fixture
- **THEN** the report records the measurement without recording a chosen fallback

#### Scenario: A test assumes an empty channel list
- **WHEN** addon code reads the active count or local General ID without a membership fixture or measurement
- **THEN** the chosen default lowers confidence and explicit empty membership removes this assumption

#### Scenario: The player is solo
- **WHEN** a realm exposes raid list access
- **THEN** access does not imply membership in a raid

### Requirement: Separate UI behavior from hook availability

The offline runner SHALL distinguish hook availability from behavior and report incomplete coverage without rounding to completion.

#### Scenario: Empty target

- **WHEN** a test hooks and calls an empty global
- **THEN** the hook fires and the call counts as defaulted
- **AND** an available UI implementation can replace the empty target without replacing stateful models

#### Scenario: UI effects

- **WHEN** fixtures supply cursor ownership, emotes, edit viewports, appearance data or managed and compact regions
- **THEN** the runner applies the supported client UI changes to those fixtures

#### Scenario: Comparable inventory

- **WHEN** an older checkout credits shared empty functions or generic widget actions as behavior
- **THEN** the comparison classifies those placeholders consistently across checkouts
- **AND** a remaining gap prevents a complete percentage

### Requirement: Observable high-use UI state and timing

The level 9 simulator SHALL expose supported settings, notice and aura state changes without a running client.

#### Scenario: Settings navigation

- **WHEN** a test registers a category, adds controls and opens the category
- **THEN** the layout preserves control order and the panel request retains the requested category and element
- **AND** predicates evaluate current values

#### Scenario: Raid messages

- **WHEN** the clock advances after a raid message
- **THEN** the appropriate client slots fade and expire using the simulated clock

#### Scenario: Aura display

- **WHEN** a Forever test sets tooltip styles and formats durations across curve points
- **THEN** the tooltip reflects the style and exact step points select the new interval

#### Scenario: Configured high-use holdout

- **WHEN** source tests are enabled for a client and a headline name used by at least three families lacks a modeled or measured answer
- **THEN** the high-use holdout reports the gap and fails

### Requirement: Connected dialog and guide state

The level 9 simulator SHALL keep popup, chat, backdrop and adventure behavior observable through client-facing methods and fixture state.

#### Scenario: Dialog queue and clock

- **WHEN** a test queues two dialogs and explicitly checks the queue
- **THEN** each check shows at most one dialog and waits for active dialogs to close
- **AND** a dialog hidden by its parent continues to count down once per simulated frame

#### Scenario: Dialog callbacks

- **WHEN** the client-specific definition file fails after writing a callback
- **THEN** the previous callback remains available and the failure is reported
- **AND** successful source callbacks use the live registry and leave the existing popup manager in place

#### Scenario: UI state

- **WHEN** an addon changes a chat tab title or applies and clears a backdrop
- **THEN** built-in frame identity remains stable and the affected texture state follows the backdrop

#### Scenario: Adventure map and journal

- **WHEN** a Forever fixture specifies quest offers and journal pages
- **THEN** accepted offers disappear, pages follow the requested offset and invalid actions do not dispatch

### Requirement: Level 9 alert queues and client callbacks

The runner SHALL respect client alert readiness and queue limits and preserve evidence of unresolved display callbacks.

#### Scenario: Forever waits for its first frame

- **WHEN** variables and the world have loaded but the first frame has not rendered
- **THEN** queued alerts wait for the first rendered frame and its deferred update

#### Scenario: Missing alert setup

- **WHEN** an alert reaches display with an unresolved setup callback
- **THEN** the runner records the missing call at display time

#### Scenario: Timed camping dialog

- **WHEN** a camping dialog opens without a time argument
- **THEN** its initial label is blank and the first timer update supplies the duration

### Requirement: Isolated source callback loading

The runner SHALL retain working base implementations when a selected client override fails to load.

#### Scenario: Failed game event override

- **WHEN** an override changes a shared handler and raises an error during loading
- **THEN** the shared implementation remains available without partial changes

#### Scenario: Static chat configuration

- **WHEN** a matching static source row changes a chat subscription
- **THEN** the selected window reflects the change and unmatched dynamic callbacks remain unresolved

### Requirement: Level 9 panel actions follow active frame state

The runner SHALL model client-specific panel state and respect opening restrictions for supported panel actions.

#### Scenario: Shared registered panel attributes

- **WHEN** a registered panel first receives a layout attribute override
- **THEN** it inherits the remaining layout attributes without notifying attribute handlers or changing the registered defaults
- **AND** showing and hiding the panel updates its active slot

#### Scenario: Bag query after toggling an equipped bag

- **WHEN** a permitted toggle opens an equipped bag
- **THEN** the open query returns its frame index on Era and true on Forever

#### Scenario: Repeated character tab request

- **WHEN** the selected character tab is requested again with onlyShow enabled
- **THEN** the character panel remains open

#### Scenario: Visible gossip rows

- **WHEN** the player-facing option helper receives the one-based index of a row on a shown gossip frame
- **THEN** the runner selects the option by that row's order index
- **AND** a hidden frame or absent row leaves the selection unchanged

#### Scenario: Objective details after quest selection

- **WHEN** Era queries objectives without specifying a row after selecting a quest
- **THEN** the runner returns the selected quest's objectives

#### Scenario: Disabled map on Forever

- **WHEN** the game rule disables the world map and the quest log is toggled
- **THEN** the map remains closed

### Requirement: Template registrations survive level 9 initialization

The runner SHALL provide working registration methods before template load handlers execute and preserve the registered unit filters.

#### Scenario: Unit event registered on load

- **WHEN** a template registers a unit event for the player and target before CreateFrame returns
- **THEN** the resulting frame reports both units in order and ignores a pet event

#### Scenario: Forever custom aura container

- **WHEN** an enabled visible container adds an aura group and a slot for a unit
- **THEN** group frame allocation is independent of the display limit
- **AND** an aura update refreshes the selected icons after filtering and sorting

### Requirement: Item references and live identity

Level 9 SHALL distinguish a slot-backed item from an item identified by a synthetic GUID.

#### Scenario: Item moved and reloaded

- **WHEN** a bag item is equipped and the same character reloads
- **THEN** the original GUID identifies the equipped record and a replacement in the bag has a different identity

#### Scenario: Item link and comparison

- **WHEN** an item link reaches the unmodified item handler and equipped comparison data is available
- **THEN** the runner shows the item reference tooltip and exposes the comparison through the client-specific comparison helper

### Requirement: Callback registration and high-use helper evidence

Level 9 SHALL separate callback registration from successful dispatch and distinguish modeled behavior from measured data in coverage.

#### Scenario: Callback added during dispatch

- **WHEN** a bound callback adds another callback and triggers the same event recursively
- **THEN** the new callback waits until the outermost dispatch finishes
- **AND** a callback removed before that point stays unregistered

#### Scenario: Table supplied by the harness

- **WHEN** a callable table consists entirely of modeled harness methods
- **THEN** the coverage probe classifies the table as modeled
- **AND** an independently hookable empty target remains defaulted for direct calls

### Requirement: Level 9 control state survives callback dispatch

The runner SHALL model settings, menu, slider, layout and scroll state for both clients and interface transition callbacks for Forever.

#### Scenario: List provider is emptied and refilled

- **WHEN** a registered table builder sees a populated list whose provider is flushed and repopulated
- **THEN** released rows are removed before the next sort and the builder receives the new row

#### Scenario: Slider interactions overlap

- **WHEN** hover and click flags overlap on a slider
- **THEN** the first flag starts interaction and the last clear ends it

#### Scenario: Settings and menu ownership

- **WHEN** a setting changes or a menu responder selects an entry
- **THEN** callbacks observe the current setting or menu owner through the shared registry

#### Scenario: Anchor removal

- **WHEN** a control clears one named point
- **THEN** other anchors retain their relative points and offsets

#### Scenario: Forever input transitions

- **WHEN** a subscriber returns to an interface style with a registered setup function
- **THEN** setup runs once for that style and priority callbacks run before normal callbacks

### Requirement: Level 9 map and feedback helpers

The runner SHALL model map hierarchy, provider and pin state, task visibility, player and mode queries, help acknowledgements, spell alerts and frame callbacks.

#### Scenario: A task starts in another zone

- **WHEN** a known calling belongs to another map and the current map is a zone
- **THEN** Forever can show the calling and Era requires a matching map

#### Scenario: An action changes its alert type

- **WHEN** the action switches from a default alert to assisted rotation
- **THEN** the previous overlay hides and the new overlay belongs to the rotation frame

#### Scenario: A scroll row is released

- **WHEN** a subscribed row is released before its size changes
- **THEN** that size change does not queue another list layout

#### Scenario: Tooltip data changes

- **WHEN** a Forever tooltip switches from a spell to a unit and is cleared
- **THEN** the primary data identifies only the current content and clears with the tooltip

### Requirement: Level 9 shared chat behavior
Level 9 SHALL share chat filter and edit state across current and legacy helpers and apply client-specific argument counts.

#### Scenario: Filter receives a short message tuple
- **WHEN** a chat message ends with a nil argument
- **THEN** Era supplies 14 argument slots and Forever retains the supplied count including the trailing nil

#### Scenario: Draft initialization
- **WHEN** the addon opens chat with a draft and advances one update
- **THEN** the selected edit box contains the draft

### Requirement: Level 9 preset and control state
Level 9 SHALL supply client-specific preset settings and model Forever bag and combat display state without attributing fixture setup to addon actions.

#### Scenario: Inspect presets
- **WHEN** an addon reads preset anchors and settings
- **THEN** the rows match the selected client snapshot

#### Scenario: Initialize controls
- **WHEN** the harness creates chat and container controls before addon use
- **THEN** setup alone records no guessed-frame warnings for the addon

### Requirement: Level 9 unit menu inheritance
The packaged runner SHALL preserve client-specific menu order and distinguish inherited getters from button overrides.

#### Scenario: Enumerate unit menu entries
- **WHEN** an addon assembles a menu containing inline groups
- **THEN** it receives the children of those groups in order with ordinary buttons intact

#### Scenario: Dynamic button availability
- **WHEN** a button overrides the base availability check and the override has no model
- **THEN** the runner does not install the unconditional base answer for that check

### Requirement: Level 9 shared UI helpers
The runner SHALL expose floating chat state and supported client formatting, tooltip, dropdown and scrolling behavior at level 9.

#### Scenario: Persist a chat window
- **WHEN** dragging stops and the window saves its geometry
- **THEN** its stored position and dimensions reflect the updated frame

#### Scenario: Tooltip wrapping
- **WHEN** the addon explicitly disables wrapping for a colored double line
- **THEN** the tooltip receives that false value and the supplied offset

### Requirement: Level 9 built-in alert setup
The offline runner SHALL route captured built-in alert queues to setup handlers that populate pooled frames from supplied state and apply client-specific overrides.

#### Scenario: Mount toast quality
- **WHEN** a mount record becomes a visible collection alert
- **THEN** Era uses epic quality and Forever uses common quality

#### Scenario: Unknown achievement
- **WHEN** an achievement alert is displayed without its required record
- **THEN** the runner rejects display and reports the unresolved setup without recording the payload

#### Scenario: Cosmetic frame reuse
- **WHEN** a Forever cosmetic alert is released and a different appearance uses the same frame before the first item loads
- **THEN** the old effect timers are cancelled and the original item callback cannot overwrite the second appearance

#### Scenario: Quest reward update
- **WHEN** a late reward matches a visible quest or invasion alert
- **THEN** the matching frame receives the reward and unrelated alerts retain their current state

### Requirement: Level 9 shared UI state
Level 9 SHALL model grid placement, magnetism, status changes and reusable control state against the selected client.

#### Scenario: Button disabled during a press
- **WHEN** a button with displaced regions is disabled during a press
- **THEN** its original anchor offsets return and the pressed state clears

#### Scenario: External popup closure
- **WHEN** an attached flyout is hidden outside its owner
- **THEN** the owner clears the open state and updates the arrow

#### Scenario: Status values
- **WHEN** a nonsecret status value changes and the same value is set again
- **THEN** the value change handler receives the changed value only once

### Requirement: Level 9 client windows
The runner SHALL use current fixture state for quest, bonus roll, unit and travel UI behavior without attributing fixture setup to addon actions.

#### Scenario: Reward controls
- **WHEN** a quest reward panel initializes and requests the same reward slot twice
- **THEN** the slot retains its button identity without creating guessed child frames for the button list

#### Scenario: Route change
- **WHEN** a player hovers a direct flight after inspecting a connecting flight
- **THEN** unused routes and distant stops are hidden

### Requirement: Shared window state at level 9

The level 9 runner SHALL reflect fixture time, account state and unit settings in supported UI controls and SHALL exclude empty extension hooks from substantive call counts.

#### Scenario: Synchronized flashes

- **WHEN** two frames join one flash group at different times
- **THEN** their phase agrees and each frame retains its own expiry

#### Scenario: Chat suggestions

- **WHEN** the player presses Escape with suggestions open
- **THEN** the suggestions close and the draft remains

#### Scenario: Nameplate settings

- **WHEN** a packed flag changes for a bound plate
- **THEN** the plate uses the new setting and adjacent flags remain intact

#### Scenario: Client windows

- **WHEN** an Era player selects a pet book without pet spells
- **THEN** the current book remains selected

#### Scenario: Tracker startup

- **WHEN** Forever receives world and variable readiness events
- **THEN** the tracker initializes without guessing missing module callbacks

### Requirement: Forever routing and known event names

The offline runner SHALL accept the event names registered through Forever's active routing tables without inferring an undocumented payload. Level 9 SHALL start the corresponding client dispatch only on explicit registration.

#### Scenario: Shared event registration

- **WHEN** a fixture initializes Forever events and replaces the trial-cap handler
- **THEN** the trial level event reaches the replacement with the original event name and payload

#### Scenario: Inactive track

- **WHEN** a handler occurs only in another track's routing table
- **THEN** the Forever routing scan does not add it

### Requirement: Shared level 9 controls

The simulator SHALL retain control state across list updates, unit changes and cooldown adjustments. It SHALL model custom camera selection independently for each model.

#### Scenario: Pause a percentage display

- **WHEN** an addon selects a percentage outside the unit interval
- **THEN** the displayed percentage clamps to the nearest bound and the cooldown remains paused

#### Scenario: Rebind a compact unit frame

- **WHEN** a compact frame changes units
- **THEN** subscriptions and display flags follow the new unit

#### Scenario: Scroll list position

- **WHEN** an addon advances the fixture clock through a list interpolation
- **THEN** the list settles at the requested bounded offset

### Requirement: Observable effects of registered game events

At level 9 the runner SHALL invoke the corresponding Forever handlers after explicit registration and SHALL expose direct unsupported dependencies without exporting internal arguments.

#### Scenario: Nested unsupported call

- **WHEN** an event handler forwards a whisper to a missing implementation
- **THEN** the report identifies that implementation without including the sender or message in the call record

#### Scenario: Spell confirmation timeout

- **WHEN** the client times out a spell confirmation
- **THEN** the handler selects the matching prompt type and spell identifier

#### Scenario: Delayed sale notification

- **WHEN** the token sale handler requests an item whose data is still loading
- **THEN** the message waits for the item name

### Requirement: Shared panel and player state

Level 9 SHALL apply the active panel geometry, visibility settings and resurrection offer state on both clients.

#### Scenario: Scale change

- **WHEN** the active viewport cannot fit an open panel including its extra width
- **THEN** the panel scales to fit and receives a scaled anchor

#### Scenario: Player recovery

- **WHEN** a valid self-resurrection succeeds while another offer is pending
- **THEN** the offer and its timer no longer appear

#### Scenario: Loss of control

- **WHEN** a panel opts out of closing on loss of control
- **THEN** it keeps its active slot when other normal panels close

### Requirement: Shared UI dependencies and confirmation state

The level 9 runner SHALL preserve supported scroll, chat, action, money and item context state across helper calls and carry Forever confirmation data through replies and timeouts.

#### Scenario: Pending spell confirmation

- **WHEN** a Forever character enters the world with active spell prompts and replies to one
- **THEN** later snapshots omit the answered prompt and retain other unexpired prompts

#### Scenario: Inventory filtering

- **WHEN** an item context selects matching equipment and bags
- **THEN** Forever exposes matching slots and tracks ownership of newly opened bags

#### Scenario: Reused confirmation frame

- **WHEN** a free gossip option follows a paid one
- **THEN** the dialog hides the previous cost and replies with the current option identifier

### Requirement: Model controls, table utilities and group interactions

The level 9 runner SHALL preserve supported camera inputs, table ordering rules, bag slot state and explicit group replies on each client.

#### Scenario: Unmeasured native camera operation

- **WHEN** an addon applies a supplied camera record without a native transform model
- **THEN** the control receives the record and the transform remains a reported default

#### Scenario: Priority queue replacement

- **WHEN** an addon changes the priority of an existing associative entry
- **THEN** the queue reorders it without creating a second entry and retains insertion order for equal priorities

#### Scenario: Group confirmation

- **WHEN** a player accepts a party conversion dialog
- **THEN** the fixture receives the corresponding group action

#### Scenario: Visible bag refresh

- **WHEN** a displayed bag slot changes and the addon requests a refresh
- **THEN** the matching button reflects the new slot state

#### Scenario: Addon calls a widget action with no simulated effect

- **WHEN** the addon uses a widget method that only records its arguments
- **THEN** the report lists its name under typed defaults without its arguments and the run cannot earn HIGH confidence
- **AND** a call from test setup alone does not lower addon confidence

### Requirement: Shared client controls and delayed item state

The level 9 runner SHALL preserve client-specific panel state, item iteration order, grouped load callbacks and local UI actions for supported fixtures.

#### Scenario: Requested visibility changes while locked

- **WHEN** an Era frame receives a visibility request while locks override it
- **THEN** the highest priority active rule controls visibility until release restores the latest requested state

#### Scenario: Grouped loads are cancelled

- **WHEN** a pending item group is cancelled before the records become available
- **THEN** later record delivery does not invoke its completion callback

#### Scenario: Muted sound toggle

- **WHEN** an addon toggles effects while all sound is disabled
- **THEN** the disabled status appears and individual sound preferences are unchanged

#### Scenario: Item context matches a bag slot

- **WHEN** an inventory helper finds a matching bag slot and its callback requests a stop
- **THEN** the helper skips equipment and all subsequent bag slots

### Requirement: Consistent empty hook accounting

The coverage probe SHALL check every modeled provider for empty Lua function bodies before crediting methods.

#### Scenario: Empty gossip hover hook

- **WHEN** an installed gossip hover method is an empty extension point
- **THEN** it counts as a default in the method inventory even if the rest of the button has working behavior

### Requirement: Level 9 unit resources and frame state
The level 9 runner SHALL distinguish primary and alternate unit power, update frame state for the affected unit and preserve the identity of a ready check initiator on each client.

#### Scenario: Alternate power changes
- **WHEN** a unit has power by type and a matching alternate power event arrives
- **THEN** its alternate frame reflects the selected power and maximum while the primary value remains independent

#### Scenario: Group member initiates a check
- **WHEN** the initiator matches the grouped player by name and realm
- **THEN** the player receives no duplicate ready prompt and unit indicators reflect the response state

#### Scenario: Unit changes
- **WHEN** an addon retargets a unit frame
- **THEN** health, mana and threat state follow the selected unit

### Requirement: Level 9 text and frame interactions
The level 9 runner SHALL preserve observable widget and frame state across text selection, button transitions, character updates, mail processing and simulated loot distribution on supported clients.

#### Scenario: Selection crosses lines
- **WHEN** a selected byte range spans multiple visible lines
- **THEN** the font string returns local rectangles consistent with its modeled character positions

#### Scenario: Control state changes
- **WHEN** a disabled button becomes enabled and receives the same enabled state again
- **THEN** the enable handler runs once

#### Scenario: Mail is pending
- **WHEN** an offline mail command is pending
- **THEN** the open-all handler waits before another retrieval

#### Scenario: Manual loot follows cleanup
- **WHEN** an automatic loot table is cleared
- **THEN** the next manual selection does not inherit an automatic collection state

#### Scenario: Character data changes
- **WHEN** the addon refreshes supported character rows
- **THEN** labels and tooltips reflect the active fixture and available stat data

### Requirement: Source-verified inherited methods
The level 9 runner SHALL bind an inherited packaged method only for an eligible child stub with a matching client, build and parent provider. Inventory results SHALL identify the parent path.

#### Scenario: Child shares its parent's implementation
- **WHEN** a source-installed child method is the same function as its declared parent and the packaged child is a census stub
- **THEN** the matching packaged model operates on the child receiver

#### Scenario: Override or unsupported source
- **WHEN** a child has its own implementation or source loading excludes its definition
- **THEN** the generator omits that inheritance link

#### Scenario: Provider or build drift
- **WHEN** the client, build or parent provider differs from the verified list
- **THEN** the runner preserves the current child method

### Requirement: Quest selection and map tracking use current fixture state

The runner SHALL resolve quest text, timers and objectives against the selected quest and expose client-specific map filter and pin updates without adding guessed reads during initialization.

#### Scenario: Select by quest ID

- **WHEN** a Forever addon selects a timed quest after the first log row by ID
- **THEN** its timer and objectives belong to that quest

#### Scenario: Hide a tracking pin

- **WHEN** a visible Forever tracking pin subscribes to target changes and then hides
- **THEN** it responds while visible and stops receiving updates after it hides

#### Scenario: Request quest lines

- **WHEN** a Forever fixture supplies quest lines for a map and the addon requests an update
- **THEN** the runner delivers a deferred update and exposes the matching records

#### Scenario: Open a quest panel

- **WHEN** a quest event opens a different panel on either client
- **THEN** the runner hides the previous panel and updates the active panel

### Requirement: Scroll state follows the active view

The level 9 runner SHALL propagate scroll and selection state between paired controls, detach replaced providers and compute linear view ranges from the current row extents.

#### Scenario: Replace a provider

- **WHEN** a list view replaces a provider and the old provider receives another row
- **THEN** the old provider no longer invalidates the view

#### Scenario: Register controls twice

- **WHEN** an addon registers a paired scroll box and bar again and changes the position
- **THEN** the other control receives one update

#### Scenario: View begins in a gap

- **WHEN** a virtualized linear view starts inside the spacing after a row
- **THEN** the visible range starts with the next row

#### Scenario: Recycle a row

- **WHEN** a Forever list view releases a row with its own narration callback
- **THEN** the original callback remains on the row

### Requirement: Intrinsic frame callbacks and map movement

The level 9 runner SHALL support event controls in XML and Lua and keep their intrinsic callback ordering when addon code replaces a handler. The map scroll controller SHALL use the configured viewport and map layers.

#### Scenario: Replace a scroll script

- **WHEN** an addon replaces the vertical scroll handler and changes the offset
- **THEN** subscribers receive the new offset before the replacement script runs

#### Scenario: Resize an event frame

- **WHEN** an addon changes a frame size and repeats the same size
- **THEN** the size callback runs once after the addon handler

#### Scenario: Create an event edit box

- **WHEN** an XML event edit box gains focus
- **THEN** the callback identifies the edit box and its native edit methods remain available

#### Scenario: Initialize map scrolling

- **WHEN** the stock map scroll container loads
- **THEN** it refers to the world map and keeps its measured canvas scale

### Requirement: Level 9 nameplate and aura updates

The level 9 runner SHALL keep nameplate frames, cast bars and displayed aura state consistent with fixture changes on both client tracks.

#### Scenario: A token changes occupants

- **WHEN** a slot receives a different GUID
- **THEN** release the old occupant before attaching the replacement and reuse the slot frame without another creation event

#### Scenario: An active plate changes size

- **WHEN** the style or size CVar changes
- **THEN** apply the new options to the active cast bar in packaged and configured modes

#### Scenario: A preview closes

- **WHEN** a settings preview with sample auras closes
- **THEN** unregister the script plate and release its unit frame

#### Scenario: A unit aura changes

- **WHEN** the displayed unit receives an aura update
- **THEN** refresh eligible buff or plate entries according to their filters and display limits

### Requirement: Level 9 model and edit controls

The level 9 runner SHALL apply frame input, scene transitions, preview icon choices and settings changes to the affected objects on both client tracks.

#### Scenario: Multiple callbacks read a movement

- **WHEN** the pointer moves before a frame
- **THEN** each reader sees the displacement and the next stationary frame sees zero

#### Scenario: A scene changes camera

- **WHEN** an orbit camera transitions with modifications retained
- **THEN** transfer the target, orientation and zoom changes relative to the previous scene without changing a separate camera

#### Scenario: A preview uses spell icons

- **WHEN** a spellbook-only icon provider has entries
- **THEN** preview casts and aura samples use available icons

#### Scenario: A setting changes

- **WHEN** a registered proxy or addon setting commits a value
- **THEN** use its backing store and registered change callbacks

#### Scenario: An edit system moves

- **WHEN** a selected system moves or snaps to another system
- **THEN** update its anchor and dirty state using the effective scale

#### Scenario: A direct loader lacks its dependency

- **WHEN** the parent initialization succeeds but a direct loader calls a known absent method
- **THEN** keep that direct call outside modeled coverage and identify the missing method

### Requirement: Level 9 talent and layout changes

The level 9 runner SHALL keep talent frames, edit layouts and settings panels consistent with supplied state across both client tracks.

#### Scenario: An edit changes rank and available currency

- **WHEN** a purchase succeeds or a rollback restores a draft
- **THEN** listeners can read the new values during node and currency callbacks and a failed purchase emits no changes

#### Scenario: A consumer edits a returned talent definition

- **WHEN** a consumer changes a definition, node list or tree record
- **THEN** later reads retain the fixture values

#### Scenario: A visible talent button is released

- **WHEN** the frame releases a button
- **THEN** clear its node mapping and edges before pooling it for reuse

#### Scenario: A template references a method

- **WHEN** an XML global value names a nested method
- **THEN** resolve raw fields without invoking fallback lookups and preserve exact global keys at older levels

#### Scenario: A predicted selection differs from the confirmed result

- **WHEN** the client reports a PvP talent update
- **THEN** discard the prediction and show the confirmed selection

#### Scenario: A player edits a saved layout or pending setting

- **WHEN** the player reverts changes
- **THEN** restore the saved state and refresh dependent controls

### Requirement: Level 9 action and status displays

Level 9 SHALL update packaged action and status display state on each supported client and preserve client-specific overrides.

#### Scenario: A button changes action page

- **WHEN** the selected slot changes to an empty action
- **THEN** the button drops its stale icon and tracks the new slot

#### Scenario: A widget bar is reused

- **WHEN** a status bar receives a replacement range and value
- **THEN** the bar uses the new limits and updates its label

#### Scenario: Animated progress crosses a level

- **WHEN** the bar advances through a level boundary
- **THEN** it completes the prior range and advances in the new range

#### Scenario: A Forever cooldown item is rebound

- **WHEN** a forced refresh uses the current cooldown ID
- **THEN** the item refreshes spell selection and invalidates the cached alert types

### Requirement: Level 9 inventory and money transitions

The level 9 client SHALL keep fully resolved equipment swaps, money displays and offer state consistent with simulated character data.

#### Scenario: A bag item displaces worn gear

- **WHEN** a complete valid equipment set moves a bag item into an occupied slot
- **THEN** the requested item is worn and the displaced item remains available in its new location

#### Scenario: An equipment move is locked

- **WHEN** a locked move would invalidate a fully resolved swap
- **THEN** the client rejects the swap without moving other items

#### Scenario: Trade money changes

- **WHEN** the target offer changes and a visible target money frame receives the corresponding event
- **THEN** the displayed amount reflects the new offer

#### Scenario: Colorblind mode changes

- **WHEN** the next money amount uses texture formatting with colorblind mode enabled
- **THEN** the value uses denomination symbols instead of coin images

#### Scenario: An offer or bank slot changes

- **WHEN** an addon refreshes a supported trade or bank item button
- **THEN** that button reflects the current simulated slot

### Requirement: Level 9 social and class display updates

The level 9 runner SHALL route supported chat and warning events and refresh social and class controls from the active fixture.

#### Scenario: A legacy edit box sends text

- **WHEN** the Era send alias receives a whisper or an inert command
- **THEN** it uses the same offline parser and history as the edit box without evaluating pasted code

#### Scenario: Boss emotes are cleared

- **WHEN** an ordinary raid warning and a boss emote are visible and the runner delivers the clear event
- **THEN** the warning remains visible and the boss emote is removed

#### Scenario: Voice controls are reused

- **WHEN** the voice slider receives a new member context and then a user change
- **THEN** only the current member receives the change and a display refresh does not write a new volume

#### Scenario: Social rows are reused

- **WHEN** a supported reputation or friend frame refreshes a row for a different record
- **THEN** the row reflects the current record and clears stale display state

#### Scenario: A multicast choice changes

- **WHEN** a seeded action slot receives a different permitted choice
- **THEN** the new action is readable and the runner signals the changed slot

### Requirement: Level 9 tooltip and menu control delivery

Level 9 SHALL keep structured Forever tooltip data consistent with rendered line state and reset supported pooled controls before reuse on both clients.

#### Scenario: A matching tooltip instance changes

- **WHEN** a displayed Forever tooltip receives an update for its primary or appended instance
- **THEN** the next refresh queries live getters again and retains the original ordering

#### Scenario: A line is consumed

- **WHEN** a registered pre-call consumes a tooltip line
- **THEN** the line is absent and its post-calls do not run

#### Scenario: A tooltip request is denied

- **WHEN** the simulated frame access check denies a delegated setter
- **THEN** the getter does not replace the displayed data

#### Scenario: A menu region is recycled

- **WHEN** an attachment is released and reacquired
- **THEN** it does not retain the former attachment's scripts or anchors

#### Scenario: A help tip is dismissed

- **WHEN** a watched help tip is forcibly hidden
- **THEN** its old target cannot reactivate the released tip

#### Scenario: An overlay is stopped

- **WHEN** the owning frame disables an active glow
- **THEN** its effect is released for reuse

### Requirement: Level 9 shared UI refresh
The runner SHALL use client quality keys and keep simulated control updates local to their receivers in both offline modes.

#### Scenario: Forever palette refresh
- **WHEN** an item quality override changes and the palette refreshes
- **THEN** related colors reflect that change and the default stays available

#### Scenario: Shared controls change state
- **WHEN** an addon refreshes community rows, world quest pins or bag controls
- **THEN** the controls reflect current fixture state and visibility

#### Scenario: Forever bank selection
- **WHEN** the selected bank tab changes
- **THEN** paging and prompts use the selected tab

### Requirement: Level 9 panel selection and refresh
The offline runner SHALL apply client-specific selection, visibility and row state to level 9 panels in both simulator modes.

#### Scenario: Icon filter or bank tab changes
- **WHEN** a popup changes its filter or a Forever bank tab changes selection
- **THEN** the selector uses current provider data and refreshes the selection

#### Scenario: Era spell lookup
- **WHEN** a spell button is outside the active pet or skill page bounds
- **THEN** slot lookup returns three nil results

#### Scenario: Help reopens
- **WHEN** an addon toggles the hidden help panel outside kiosk mode
- **THEN** the panel opens and can reflect ticket status updates

#### Scenario: Statistics tree collapses
- **WHEN** a Forever statistics category collapses
- **THEN** the scroll layout excludes hidden children

#### Scenario: Friendship faction changes
- **WHEN** the requested faction differs from the current gossip faction
- **THEN** reputation data excludes the unrelated friendship

### Requirement: Callback inheritance across source load phases
The inheritance generator SHALL resolve loader-created callback wrappers to their original function identities before checking inheritance.

#### Scenario: A late row inherits a registry callback
- **WHEN** a row inherits a wrapped registry method and both the original source and installed provider match
- **THEN** the packaged row can use the parent method with independent callback state

#### Scenario: A row supplies its own loader
- **WHEN** the row implements its own OnLoad
- **THEN** the generated registry methods leave that implementation intact

### Requirement: Level 9 unit control state
The runner SHALL share current unit, selection and control state across modeled menu actions and callbacks.

#### Scenario: Unit selection changes
- **WHEN** an addon selects a role or toggles a raid marker
- **THEN** subsequent roster and marker queries reflect the change

#### Scenario: Clear a frame attribute
- **WHEN** a level 9 handler clears its own dispatch key
- **THEN** the key is removed without recursive dispatch and the call reports whether the key existed

#### Scenario: Existing Forever ping icon
- **WHEN** the current unit receives or loses a ping
- **THEN** its existing icon updates while direct template creation stays forbidden

#### Scenario: Change content pages
- **WHEN** a grid changes page
- **THEN** it updates the visible entries and reuses frames

#### Scenario: Cancel a held gamepad binding
- **WHEN** a Forever binding is superseded while held
- **THEN** its pending action is canceled

### Requirement: Level 9 widget state removal
The runner SHALL remove active widget state on a supported clear and withhold modeled status from a generic clear without a matching setter slot.

#### Scenario: Reuse controls
- **WHEN** scripts, a text selection, parent key or button texture are cleared
- **THEN** subsequent events, insertion and reads do not reuse the cleared state

#### Scenario: Clear visual overrides
- **WHEN** fog, slice or radial state is cleared
- **THEN** the affected getters return the initial simulated values without altering unrelated state

#### Scenario: Inherited hook
- **WHEN** a source-verified method is an empty extension hook
- **THEN** the generator excludes it from the inherited methods manifest

### Requirement: Level 9 interactive control state
The runner SHALL maintain consistent playback and callback state for queue controls, tutorial watchers and reward rows.

#### Scenario: Group playback
- **WHEN** a playing animation group receives another true SetPlaying call
- **THEN** the clock continues and the start callback does not repeat

#### Scenario: A control changes state
- **WHEN** a Forever queue changes readiness, a tutorial watcher leaves or a reward row changes data
- **THEN** callbacks and displayed values use current fixture state

### Requirement: Offline client panels and diagnostics
The level 9 runner SHALL preserve failures through stock error observers, limit dump input to data inspection and expose client-specific panel behavior.

#### Scenario: Diagnostic text contains a call
- **WHEN** an addon submits a function call to the dump command
- **THEN** neither mode executes the call and the runner records a default

#### Scenario: Stock error panel observes a failure
- **WHEN** the default handler receives an error after stock panel initialization
- **THEN** the panel groups repeated messages with identical stacks and the runner retains the failure

#### Scenario: Forever rows read fixture state
- **WHEN** an addon updates a collection, tracking or companion row
- **THEN** the row reflects the supplied Forever state without adding those helpers to Era

### Requirement: Direct calls to verified client extension hooks
Level 9 SHALL keep verified inherited hooks separate from substantive methods and report direct empty calls as defaults.

#### Scenario: Inherited empty hook
- **WHEN** the configured child shares an empty parent function and the matching packaged parent is explicitly marked as a hook
- **THEN** the child hook is eligible for the separate hook list and direct calls count as defaults

#### Scenario: Addon override
- **WHEN** an addon replaces an empty hook with its own method
- **THEN** the override runs without recording an empty client call

#### Scenario: Last chat window cleared
- **WHEN** the chat utility clears the last active window
- **THEN** the alias returns nil and its modeled accessors distinguish it from a missing frame

### Requirement: Button dispatch and native evidence
The level 9 runner SHALL distinguish handled click phases from verified native outcomes.

#### Scenario: Button remapped
- **WHEN** a press resolves a different button from the unit disposition
- **THEN** the runner resolves the unit again before invoking a supported callback

#### Scenario: Native action
- **WHEN** addon code submits a macro action to the offline click handler
- **THEN** the handler reports the selected phase without executing the macro and the call lowers confidence

### Requirement: Tracking controls and template evidence
Level 9 SHALL preserve requested region layers and identify unsupported spell data and client-specific controls.

#### Scenario: Unknown categories
- **WHEN** addon code reads spell diminishing returns without a fixture
- **THEN** the fallback limits confidence on either client

#### Scenario: Forever tracking
- **WHEN** a Forever fixture supplies categories and timer updates
- **THEN** the status tray follows the fixture and releases expired items while Era exposes only the shared native API

#### Scenario: Region layer
- **WHEN** an addon creates a texture, line or mask with a layer and sublevel
- **THEN** its initial draw layer and sublevel match those arguments

#### Scenario: Recorded template rejection
- **WHEN** the probe reproduces the forbidden template error on a different build
- **THEN** it identifies the observation build and classifies the result as modeled

### Requirement: Shared controls preserve receiver state
Level 9 SHALL keep settings, message history and map state local to each receiver while sharing their client-defined callbacks.

#### Scenario: Combined controls
- **WHEN** an addon constructs a checkbox and a slider in the same row
- **THEN** both settings, labels and the slider options remain accessible through the row

#### Scenario: Scrolling messages
- **WHEN** an addon creates a scrolling message frame and changes its size
- **THEN** the intrinsic size handler invalidates line layout without discarding history

#### Scenario: Separate maps
- **WHEN** an addon adds a data provider to one canvas
- **THEN** provider ownership and event registrations apply to that canvas

### Requirement: Forever viewer caches
The level 9 runner SHALL resolve Forever viewer data from the active fixture and preserve older totem return shapes.

#### Scenario: Timed totem
- **WHEN** a Forever totem supplies a rate and spell ID
- **THEN** the viewer can use those fields and reuse the current frame's cache

#### Scenario: Legacy fixture
- **WHEN** a totem supplies neither optional field
- **THEN** GetTotemInfo retains the original five results

### Requirement: Attached scroll views and client control fixtures

The offline runner SHALL bind grid rows to visible provider data and model supplied client controls on supported clients.

#### Scenario: Grid changes range

- **WHEN** an addon appends grid rows and scrolls to the end
- **THEN** the last row exposes its data and the first offscreen row leaves the active range

#### Scenario: Client controls consume fixture state

- **WHEN** an addon supplies channel controls, Edit Mode settings or Forever tracker blocks
- **THEN** selection, visibility or block layout follows the supplied state
- **AND** the inventory distinguishes modeled behavior from measured evidence

### Requirement: Interface control and startup simulation

The offline runner SHALL use the active event registry and support client-specific control fixtures without executing console input or submitting reports.

#### Scenario: Source replaces a registry before listener registration

- **WHEN** a client registers a one-shot listener with a required payload or waits for several events
- **THEN** the active registry delivers the callback once after its conditions are met

#### Scenario: Supplied interface controls

- **WHEN** an addon updates a dialog, scalable font, report category or console completion
- **THEN** fixture controls reflect the client-specific state transition
- **AND** a direct addon report submission raises the protected call error

### Requirement: Reusable settings, notifications and encounter rows

The offline runner SHALL preserve client-specific state transitions for supplied settings and alert controls and Forever encounter windows.

#### Scenario: Settings controls release or lose focus

- **WHEN** a loot or speech row is released or a Forever push-to-talk control locks mid-chord
- **THEN** the released row stops receiving changes or the partial chord is discarded, respectively

#### Scenario: Visible notification order changes

- **WHEN** a queued social notification becomes visible
- **THEN** its anchor follows the previous visible alert and container justification

#### Scenario: Forever refreshes an encounter

- **WHEN** an addon retains scroll position and the row count stays the same
- **THEN** existing row objects reflect the updated session and discard obsolete fields
- **AND** the container controls background opacity

### Requirement: Panel lifetime and control state

The offline runner SHALL support active panel subscriptions after source initialization and preserve client-specific control behavior.

#### Scenario: Meter window reuse

- **WHEN** a Forever meter window reopens
- **THEN** the window receives updates once and retains saved preferences without restoring a stale encounter ID

#### Scenario: Runtime subscriptions

- **WHEN** a panel creates a frame or registers a callback after the loader finishes
- **THEN** its subscriptions receive events while startup placeholders stay isolated

#### Scenario: Control changes

- **WHEN** a fixture changes a quick keybinding, roster selection, spell button or transform control
- **THEN** the current button and menu state reflect that input on supported clients

### Requirement: Main menu controls and error messages

The level 9 runner SHALL expose client-specific menu and bag state and apply the client message filter when a stock error frame receives a message.

#### Scenario: Bag layout uses the registered buttons

- **WHEN** a populated bag bar computes layout with local UI source enabled
- **THEN** it uses the same registered bags as the packaged simulator

#### Scenario: Repeated errors reuse the message

- **WHEN** a throttled error arrives twice with the same text and ID
- **THEN** the second delivery reuses the first font string and any active flash expires on the simulated clock

#### Scenario: Temporary suppression expires

- **WHEN** Forever suppresses messages for one frame
- **THEN** new external errors are hidden until the scheduled reset runs

### Requirement: Social panel state and controls

At level 9 the runner SHALL reflect supported social state in panel visibility, selection and status events. Forever controls SHALL remain scoped to the client inventory that defines them.

#### Scenario: Availability changes while the social panel is open

- **WHEN** a Forever character snapshot changes effective Quick Join availability after initialization with queue support
- **THEN** the open panel updates its tabs, removes unavailable content and preserves other available options

#### Scenario: Social system becomes unavailable

- **WHEN** the social UI flag changes from enabled to disabled
- **THEN** the runner delivers a single status event with the new state and the active panel closes

#### Scenario: Invalid social settings

- **WHEN** a Forever fixture supplies a non-boolean value for a social system or Quick Join flag
- **THEN** the runner rejects that snapshot and retains the previous state

#### Scenario: Shared panel and block actions

- **WHEN** an addon toggles a registered panel or selects a blocked account by index
- **THEN** both client simulations expose the current panel registration and an independent block selection

### Requirement: Communities and invitation lifecycle

Level 9 SHALL connect the stock community controls to club, stream and invitation state on both clients.

#### Scenario: Reopening a panel

- **WHEN** the player closes a community panel and opens it after the invitation list changes
- **THEN** the named list releases its subscriptions while hidden and refreshes from the latest state when shown

#### Scenario: Reviewing a ticket

- **WHEN** a valid ticket response arrives after a link click
- **THEN** the panel displays the pending ticket without joining the club and removes it when the club becomes subscribed

#### Scenario: Ticket lifetime

- **WHEN** a test creates a timed club ticket
- **THEN** the native duration uses seconds and the resulting creation and expiry timestamps use microseconds

#### Scenario: Club finder response timing

- **WHEN** the client finds an existing club posting
- **THEN** the caller can read the cache before the recruitment response arrives on the virtual clock

#### Scenario: Restricted languages

- **WHEN** a test configures available languages with restrictions
- **THEN** the current locale respects restrictions while the recruitment dropdown can request the full ordered list

### Requirement: Guild controls and member records

The level 9 simulator SHALL route supported guild controls to the selected guild and rank on both clients.

#### Scenario: Saving bank permissions

- **WHEN** the guild leader saves permissions without a replacement rank name
- **THEN** the name remains intact and the permissions follow the rank through moves and adjacent deletions

#### Scenario: Switching editor modes

- **WHEN** the user switches from a guild message to guild information
- **THEN** the editor loads the new text and removes the message submission handler for Enter

#### Scenario: News and rewards

- **WHEN** the guild panel reads news or rewards
- **THEN** the visible rows use the current filters and guild records

#### Scenario: Single preference change

- **WHEN** the client supports preferred play settings and submits a change to one choice with zero for the other
- **THEN** the unchanged choice and its timestamp remain intact

### Requirement: Stateful guild interactions

Level 9 SHALL preserve guild permissions and route interactions using each client’s supported controls.

#### Scenario: Switching tabs on Era

- **WHEN** the guild tab opens from an already visible Friends panel
- **THEN** the roster reflects the selected view and the player can return to the Friends list

#### Scenario: Deferred rename responses

- **WHEN** a Forever guild rename request succeeds
- **THEN** the response reaches the pending callback on the next simulated tick and refund eligibility uses the panel clock

#### Scenario: Hidden bank tab

- **WHEN** a hidden tab contains text and transactions
- **THEN** neither query exposes the records

#### Scenario: Withdrawing a stack

- **WHEN** a guild bank stack moves into a bag with a finite withdrawal allowance
- **THEN** only a successful move consumes the allowance and a full bag leaves the source unchanged

#### Scenario: Repair limit

- **WHEN** a guild repair exceeds the available allowance
- **THEN** neither the character nor the guild pays and durability remains unchanged

#### Scenario: Contributor response

- **WHEN** a Forever test requests an uncached guild achievement member list
- **THEN** the list becomes visible on the next tick and only for the requested achievement

### Requirement: Build-specific inventory scope

The runner SHALL retain every inventory class and report reviewed disabled workflows separately only with matching client build evidence.

#### Scenario: Disabled feature with shared APIs
- **WHEN** a matching capture returns false for a reviewed feature gate
- **THEN** dedicated workflow entries identify the gate and shared calls remain active

#### Scenario: Uncertain availability
- **WHEN** evidence is missing, conflicting or from another build
- **THEN** affected entries remain active

#### Scenario: Excluded UI addon
- **WHEN** an addon manifest excludes the selected game type
- **THEN** local source loading skips the addon even if an allow list matches

### Requirement: Observable widget interactions

At level 9 the runner SHALL evaluate overlap in screen space and preserve the supported client's region state and input callbacks.

#### Scenario: Overlapping scaled regions
- **WHEN** anchored regions with different effective scales overlap
- **THEN** intersection is true in either order and becomes false when separated

#### Scenario: Independent layout flags
- **WHEN** an addon changes one region's layout collapse flag
- **THEN** only that region reflects the change and protected frames keep their value in combat

#### Scenario: Delegated drag
- **WHEN** a visible source transfers capture and then hides during drag start
- **THEN** the visible delegate receives the stop callback and hooks

#### Scenario: Aborted drag
- **WHEN** the owner aborts during drag start
- **THEN** the runner stops once and skips the movement delta

#### Scenario: Scripted focus
- **WHEN** a Forever region accepts scripted focus
- **THEN** enter and leave scripts receive the motion flag without moving keyboard focus

### Requirement: Active client state and formatting

At level 9 the runner SHALL resolve item locations, reward metadata, manual clocks and text formatting from the current simulation.

#### Scenario: Same ID replaces a held stack
- **WHEN** a fixture rebuilds the source inventory without an explicit cursor
- **THEN** the old pickup cannot remove the new stack

#### Scenario: Mutable quest records
- **WHEN** a caller edits a returned reward spell record
- **THEN** the next lookup retains the original fixture values

#### Scenario: Manual duration clock
- **WHEN** a duration uses a manual clock
- **THEN** game time alone does not advance that duration

#### Scenario: Local texture markup
- **WHEN** text mixes a known addon texture with numeric textures
- **THEN** loose-file stripping preserves the numeric textures

### Requirement: Interactive scroll controls

Level 9 SHALL apply supported list, dropdown and layout state changes to their backing data on both clients.

#### Scenario: Delegated drop
- **WHEN** a row drag reaches a valid target with reordering enabled
- **THEN** the provider reflects the move and the drag releases its preview before finalization

#### Scenario: Ancestor drop
- **WHEN** a tree drag targets a descendant of the source
- **THEN** the provider retains its hierarchy

#### Scenario: Menu generation
- **WHEN** a hidden settings dropdown generates a selected row
- **THEN** its selection translator is available during initialization

#### Scenario: Resizing and scrolling
- **WHEN** layout or scrolling input updates
- **THEN** simulated child bounds and cursor visibility drive sizing and scroll commands

### Requirement: Shared panel actions track their underlying records

Level 9 SHALL apply supported raid, chat, spell search and inventory actions to the matching records on each client.

#### Scenario: Raid role assignment
- **WHEN** a member receives a main tank assignment
- **THEN** its one-based roster entry and role sorting reflect the assignment

#### Scenario: Atomic layout
- **WHEN** a block exceeds the remaining row width
- **THEN** layout retries on a fresh row without repeatedly wrapping an oversized block

#### Scenario: Chat window selection
- **WHEN** a message group is toggled
- **THEN** the selected window's subscriptions change independently of speech preferences

#### Scenario: Spell search refresh
- **WHEN** a full search runs after the supplied spell slots change
- **THEN** filter results use the updated slots

#### Scenario: Delayed item deletion
- **WHEN** a Forever item GUID expires before the request commits
- **THEN** the replacement stack and unrelated cursor remain intact

### Requirement: Shared list and channel controls preserve offline selection and cleanup

The level 9 fake client SHALL support shared search, scrolling, unit position and channel control transitions on Classic Era and Forever.

#### Scenario: Search and autocomplete

- **WHEN** an edit box cycles past visible results or accepts an autocomplete suffix
- **THEN** selection wraps or the cursor remains at the end of the typed prefix respectively

#### Scenario: Scroll updates

- **WHEN** a scroll box queues multiple updates before the next tick
- **THEN** it coalesces updates and restores the size handler

#### Scenario: Unit position queries

- **WHEN** a frame requests inactivity status again before the configured delay expires
- **THEN** the cached result supplies the color decision

#### Scenario: Channel panel refresh

- **WHEN** the list refreshes with the selected channel still present and the panel then closes
- **THEN** selection survives refresh and the panel releases stream focus on hide

### Requirement: Timed animation, panel and widget controls preserve state

The level 9 harness SHALL model timed animation transitions and shared panel, voice and widget controls for Classic Era and Forever.

#### Scenario: Synchronized playback

- **WHEN** a synced group replays with the same key after one or more cycles
- **THEN** playback starts at the elapsed offset within the current cycle and clearing the key resets the offset

#### Scenario: Animation interruption

- **WHEN** a scripted translation finishes early or a health loss overlay receives a full heal
- **THEN** the translation releases its lock or the overlay clears its pending animation respectively

#### Scenario: Widget set replacement

- **WHEN** a container switches widget sets
- **THEN** it releases obsolete widgets and updates registration for the new set

#### Scenario: Panel and voice state

- **WHEN** a panel changes its portrait or a headset receives a pending connection event
- **THEN** the corresponding portrait layers or pending controls reflect the change

### Requirement: Social frame and listing state follows the selected unit or club

The level 9 harness SHALL support stock party, community, listing and voice activity state transitions on Classic Era and Forever.

#### Scenario: In-game party template

- **WHEN** an in-game template and a character selection template share a name
- **THEN** extraction prefers the in-game definition and party slots use the corresponding unit frame mixin

#### Scenario: Community menu action

- **WHEN** the player selects a member role or opens a removal confirmation
- **THEN** the handler passes the selected club and member identifiers to the corresponding service or dialog

#### Scenario: Voice activity resumes

- **WHEN** a member resumes speech during the release delay
- **THEN** the notification updates the existing speaker row

#### Scenario: Listing role changes

- **WHEN** a listing changes the selected roles successfully
- **THEN** the role update event exposes the new values and returned tables cannot change stored choices

### Requirement: Stock dialog and settings callbacks update offline state

The level 9 harness SHALL preserve confirmation, edit, registration and filter behavior for supported controls on Classic Era and Forever.

#### Scenario: Edit a member note

- **WHEN** a user submits the selected member's note and then cancels a second edit
- **THEN** the club retains the first value and the hidden editor clears its text

#### Scenario: Reuse a friend dialog

- **WHEN** a Battle.net note follows a character note
- **THEN** each submission addresses only the corresponding account or character

#### Scenario: Delay party decline

- **WHEN** the invitation appears
- **THEN** the decline button becomes available after half a second on the virtual clock

#### Scenario: Register settings

- **WHEN** a callback registers before both in-game readiness events
- **THEN** the callback waits for both events before running

#### Scenario: Select a combat log filter

- **WHEN** a quick button selects an event filter
- **THEN** the active filter reflects the selected sources and destinations

### Requirement: Social commands and stock controls preserve client state

The level 9 harness SHALL route supported direct social command callbacks and update stock settings and indicator state on Classic Era and Forever.

#### Scenario: Open Who before opening group finder

- **WHEN** a direct Who callback receives an empty query and the client permits lookup
- **THEN** it selects the client-specific tab and sends the zone query within player level bounds

#### Scenario: Block an invalid channel operation

- **WHEN** the supplied player name exceeds the client byte limit
- **THEN** the command reports a usage error without invoking the channel operation

#### Scenario: Change a setting

- **WHEN** a registered language, accessibility or subtitle setting changes
- **THEN** the affected notice or preview reflects the current value

#### Scenario: Leave durability edit mode

- **WHEN** the preview ends
- **THEN** ordinary damage state controls visibility again

### Requirement: Map point and scene callbacks reflect active client state

Level 9 SHALL use the active client timer units, cache ownership and stock scene controls when exercising supported map points and pet selection.

#### Scenario: A timed area has no reading

- **WHEN** the fixture marks a point timed without an expiration
- **THEN** its timed flag remains true and the remaining time is absent

#### Scenario: Map data changes

- **WHEN** a Forever quest cache is cleared
- **THEN** the next task and quest reads rebuild their lists and the area cache remains valid

#### Scenario: A map pin is reused

- **WHEN** a Forever pin changes from animated highlight to bounty ring
- **THEN** its highlight is hidden and the ring is shown

#### Scenario: Select a stable pet

- **WHEN** a Forever pet has a valid scene and recognized specialty
- **THEN** the scene applies the corresponding background and updates the pet actor through the panning scene

### Requirement: Layout controls and action buttons preserve selection and scope

Level 9 SHALL distinguish user selection from internal updates, preserve account and character scope on reload and follow supported action button drag rules on Classic Era and Forever.

#### Scenario: Restore a dropdown selection

- **WHEN** an extra action returns no replacement after the selection was cleared
- **THEN** a valid previous selection is restored without a user load callback

#### Scenario: Change characters and return

- **WHEN** a second character adds an account layout and the first character returns
- **THEN** the first character sees the shared layout and retains the selected character layout at its new position

#### Scenario: Copy an action icon

- **WHEN** a permitted drag starts with an icon selector open
- **THEN** the cursor receives the action and the original slot remains populated

#### Scenario: Load the unsaved changes dialog

- **WHEN** shared dialog setup checks the optional name, scope and accept controls
- **THEN** each absent control remains nil and adds no guessed key

#### Scenario: Reload with a timed map point

- **WHEN** the same character reloads partway through a point countdown
- **THEN** the remaining time reflects elapsed fixture time

### Requirement: Shared controls use fixture state

Level 9 SHALL use client settings, time and unit context for supported alert, clock, chat and popup controls on Classic Era and Forever.

#### Scenario: Read alert options

- **WHEN** the client stores a zero-based alert option
- **THEN** the matching one-based dropdown row is selected

#### Scenario: Reset private aura settings

- **WHEN** a settings override is reset
- **THEN** the container returns its default value

#### Scenario: Inspect a unit

- **WHEN** a unit popup evaluates inspection
- **THEN** the unit context determines whether inspection is available

#### Scenario: Refresh a Forever bag

- **WHEN** a bag refreshes after a search
- **THEN** its item buttons reflect the current slot range and search results

### Requirement: Map and panel controls preserve interaction state

Level 9 SHALL preserve supported panel input, world map transitions and Forever pin and visual alert state when local UI source is absent.

#### Scenario: Resize without user input

- **WHEN** the target changes size without an active resize handle
- **THEN** the original size handler runs on both clients and only Era enforces the handle bounds

#### Scenario: Finalize an edited slider value

- **WHEN** a player finalizes a value above the slider maximum
- **THEN** the slider receives the maximum and the user input flag

#### Scenario: Configure map dimensions

- **WHEN** the map initializes its maximize and minimize buttons
- **THEN** it uses the corresponding client dimensions and connects both callbacks

#### Scenario: Display a Forever toast

- **WHEN** a toast is already displaying and a new display event arrives
- **THEN** the active toast prevents a second immediate display

### Requirement: Forever gamepad controls retain page and flyout state

Level 9 SHALL distinguish standard gamepad storage from reserved positions and the possess page on Forever.

#### Scenario: Resolve a reserved button

- **WHEN** a caller requests storage for a button in positions five through eight
- **THEN** no action slot is returned and position nine immediately follows position four in storage

#### Scenario: Skip an unavailable special page

- **WHEN** the player changes pages backward from the first page without an available possess page
- **THEN** the last standard page becomes current

#### Scenario: Replace a flyout

- **WHEN** a second button opens a flyout
- **THEN** the first popup resumes inheriting alpha and only the second ignores parent alpha

### Requirement: Local module imports stay in the importing addon

Level 9 SHALL resolve dotted relative module names from successful exports in the importing file's directory or its descendants.

#### Scenario: A nested file imports a sibling

- **WHEN** the addon root and a child directory both export a utility with the same name
- **THEN** an import from the child resolves the sibling and cannot traverse to the parent

### Requirement: Interface controls preserve state across updates

Level 9 SHALL apply supported settings, target and Edit Mode updates on both clients and preserve the fixture's panel registrations when loading local definitions.

#### Scenario: Resize a chat frame

- **WHEN** Edit Mode changes the component dimensions together
- **THEN** the combined change produces one position update

#### Scenario: Load partial currency and mail source

- **WHEN** currency and mail definitions run without the complete panel manager
- **THEN** they leave existing currency and mail registrations intact

#### Scenario: Page through Forever mail

- **WHEN** the mouse wheel selects a disabled page button
- **THEN** the inbox stays on the current page

#### Scenario: Finish a Forever swing

- **WHEN** an out-of-range update arrives during an active timer
- **THEN** the indicator waits for expiration before dimming and stops its update script

#### Scenario: Prioritize a Forever aura tooltip

- **WHEN** the queue has space and a new priority aura replaces the current tooltip
- **THEN** the previous timer is cancelled and waiting entries keep their relative order

### Requirement: Shared UI helpers preserve frame state

Level 9 SHALL use current frame state for supported chat, compact unit, merchant, scroll and panel helpers on both clients.

#### Scenario: Copy docked chat settings

- **WHEN** settings are copied to a locked docked frame
- **THEN** the frame keeps its docked lock state

#### Scenario: Scroll to an oversized entry

- **WHEN** a row is taller than its scroll frame
- **THEN** scrolling to the row keeps its top visible at the selected scroll step

#### Scenario: Replace the widget layout handler

- **WHEN** a Forever player choice lays out its option widgets after the public handler changes
- **THEN** the replacement receives the layout calls with and without local UI source

### Requirement: Untagged empty callbacks receive no implementation credit

The inventory probe SHALL apply the empty-body rule to untagged harness functions after identifying generated stubs and recordings.

#### Scenario: A dialog has an empty cancel handler

- **WHEN** an untagged dialog performs an action on accept and does nothing on cancel
- **THEN** the accept callback is modeled and the cancel callback is defaulted

### Requirement: Map and frame interactions use local state

Level 9 SHALL model supported group map, raid manager, dropdown and preview interactions on both clients.

#### Scenario: Cancel an effect

- **WHEN** the controller cancels a started effect
- **THEN** the scene releases its actor and removes the controller

#### Scenario: Wait for an effect behavior

- **WHEN** the actor finishes before its behavior
- **THEN** the finish callback runs and resolution waits for the behavior

### Requirement: Transaction controls and client state

Level 9 SHALL preserve client-specific transaction arguments and update supported map, player and combat alert controls from current state.

#### Scenario: Reuse a purchase dialog for a deposit

- **WHEN** a player opens a deposit after confirming a purchase
- **THEN** the purchase total is hidden and Enter submits the entered amount in copper

#### Scenario: Cancel pending equipment

- **WHEN** a pending equipment dialog closes
- **THEN** the cancellation receives the slot number from the client-specific payload

#### Scenario: Preview an alert on Forever

- **WHEN** a sound preview includes a spoken label
- **THEN** the sound request waits for the speech completion event

### Requirement: Dialog and control state follows the current selection

Level 9 SHALL use current choices for quest, resurrection, pet bar, settings and shared input controls on both clients.

#### Scenario: Change a quest reward before confirmation

- **WHEN** the reward selection changes while a confirmation is open
- **THEN** accepting submits the current reward choice

#### Scenario: Lose a resurrection option

- **WHEN** a player clicks a self-resurrection choice that is no longer usable
- **THEN** the dialog requests release instead of using the stale choice

#### Scenario: Wait for a resurrection decision

- **WHEN** a resurrection offer without a timer has an available self-resurrection option
- **THEN** the decline button stays disabled for one second

### Requirement: Addon preferences and shared control state

Level 9 SHALL resolve installed addons by name or index and preserve supported selection state in the addon list, search, speech and item controls.

#### Scenario: A dependency is shared

- **WHEN** an addon requires two addons with a common prerequisite
- **THEN** AddOnUtil loads that prerequisite once before its dependents

#### Scenario: Restore after a failed load

- **WHEN** a caller requests enablement restoration and loading fails
- **THEN** the previous enablement is restored and the failure reason is returned

#### Scenario: Undo a selection

- **WHEN** a player reverses the only pending enablement change
- **THEN** the addon list no longer requests a reload

### Requirement: Navigation and tracking controls preserve widget state

Level 9 SHALL preserve the XML button label and model supported navigation, key, chat and status controls on both clients.

#### Scenario: Reuse a navigation button

- **WHEN** a button with an XML font string under the text key receives new text
- **THEN** the font string remains attached and shows the new value

#### Scenario: Add two grid controls before the next frame

- **WHEN** two controls invalidate the same grid before layout runs
- **THEN** one deferred update lays out both controls

#### Scenario: Remove the last combat filter

- **WHEN** deletion is requested with one filter left
- **THEN** the filter stays available

### Requirement: Social and action controls dispatch current choices

Level 9 SHALL model supported action bar, gossip, friends and dialog controls for Classic Era and Forever while preserving loaded UI handlers.

#### Scenario: Show a confirmation directly

- **WHEN** a script shows a generic confirmation before any wrapper call and clicks accept
- **THEN** the dialog uses the supplied label and calls the supplied callback

#### Scenario: Retry a channel invitation

- **WHEN** Enter fails to join a channel and a later attempt succeeds
- **THEN** the first attempt keeps the dialog open and only the successful attempt records membership

#### Scenario: Choose how to leave settings

- **WHEN** the user chooses apply and exit on the discard prompt
- **THEN** the panel commits before exiting

### Requirement: Inventory and viewer controls preserve client state

Level 9 SHALL model supported bag, stat, cooldown viewer and command callbacks according to the active client surface.

#### Scenario: Reuse a friend row without an ID

- **WHEN** Era checks summon eligibility before a row has a friend ID
- **THEN** it returns false for both visibility and enablement without querying a friend

#### Scenario: Inspect damage without a slot

- **WHEN** Forever calculates a damage range without a weapon inventory type
- **THEN** the call fails

#### Scenario: Guard an existing target marker

- **WHEN** a marker command uses the tilde prefix on a marked target
- **THEN** the existing marker remains unchanged

#### Scenario: Apply bar options to an icon viewer

- **WHEN** a non-bar viewer receives the inherited empty bar settings hooks
- **THEN** the hooks leave its layout unchanged and receive no modeled credit

### Requirement: Timed instance prompts and pooled control state

Level 9 SHALL support optional boot and pending lock timers in character lockouts and preserve logical selection on supported pooled controls.

#### Scenario: Expire a pending lock

- **WHEN** an enforced lock reaches its deadline without a reply
- **THEN** the dialog closes without accepting or declining and saved instances remain unchanged

#### Scenario: Reply before expiry

- **WHEN** a player declines an active lock and a second response follows
- **THEN** the first response remains recorded and the pending timer returns zero

#### Scenario: Reuse a popup

- **WHEN** a dialog with boss tooltip scripts hides
- **THEN** the pooled text region releases its hover handlers

#### Scenario: Follow a nested control

- **WHEN** Forever navigation scrolls a row into a different pooled frame
- **THEN** selection follows the corresponding child in the replacement row

### Requirement: Spellbook and layout controls retain current state

Level 9 SHALL model supported spellbook, tooltip, edit mode and cooldown layout handlers using the active client surface.

#### Scenario: Replace pooled status bars

- **WHEN** the caller shows a new status bar without text after adding two labeled bars
- **THEN** one active bar remains and its label is empty

#### Scenario: Size an embedded tooltip

- **WHEN** an addon changes the embedded item's GetSize result
- **THEN** the padding calculation uses the returned dimensions

#### Scenario: Distinguish quest reward types

- **WHEN** the caller requests a choice reward in an embedded tooltip
- **THEN** Forever reads the choice and Era uses the fixed reward at that index

#### Scenario: Reject a sixth layout

- **WHEN** Forever checks the layout limit and all five slots are in use
- **THEN** the add operation leaves the existing layouts unchanged

### Requirement: Group headers and tutorial and gamepad callbacks

Level 9 SHALL model group and pet headers on both clients, aura headers on Era and tutorial and gamepad callbacks on Forever.

#### Scenario: Refresh a group

- **WHEN** group membership changes and the caller updates a header
- **THEN** the header orders eligible units and reuses existing children

#### Scenario: Interrupt a tutorial

- **WHEN** the parent shuts down with an active child
- **THEN** the child receives an interruption and deferred completion can run

#### Scenario: Read a modifier delay

- **WHEN** the caller sets a numeric delay and presses a target modifier
- **THEN** the timer uses the configured delay and a chord can cancel feedback

#### Scenario: Cancel target selection

- **WHEN** the player cancels an active target modifier
- **THEN** the filter clears without selecting the nearest unit

### Requirement: Map providers preserve client-specific marker behavior

Level 9 SHALL model the supported regional, group, quest and vignette map callbacks for each client and accept optional Forever fog and POI classification data.

#### Scenario: Remove a duplicate marker

- **WHEN** one of two unique vignettes with the same ID disappears
- **THEN** the provider retains the surviving GUID and matching pin at the same index

#### Scenario: Hide the vignette provider

- **WHEN** a visible provider is hidden
- **THEN** it unregisters the update event and cancels its ticker

#### Scenario: Refresh map fog

- **WHEN** the Forever fog update event arrives with new settings for the same fog ID
- **THEN** the frame reapplies the new mask scalar

#### Scenario: Select points of interest

- **WHEN** a Forever map contains a point marked as both an event and a race
- **THEN** both filtered lists include that point in map order

#### Scenario: Remove an Era quest provider

- **WHEN** the base handler clears the owning map before quest callback removal
- **THEN** the handler reports the failed lookup and the callbacks remain registered

### Requirement: Tutorial queues and client controls preserve transitions

Level 9 SHALL reproduce the supported tutorial callbacks on Forever and console and edit controls on both clients.

#### Scenario: Lock an inventory item

- **WHEN** an item lock matches the bag and slot of the current tip
- **THEN** the tutorial restarts and continues listening for completion without duplicating its queue entry

#### Scenario: Select automatic tutorials on Forever

- **WHEN** a player qualifies for specialization help
- **THEN** the client selects the talent micro button and keeps automatic talent point and starter build tips disabled

#### Scenario: Acknowledge a profession tip

- **WHEN** the player acknowledges the first profession tip and the tutorial completes
- **THEN** subsequent attempts check the completion bit and skip the tip

#### Scenario: Filter console messages

- **WHEN** the user changes the message filter
- **THEN** the console rebuilds the display from saved history using case-insensitive matching

#### Scenario: Refresh an edit dialog

- **WHEN** the user drags a setting slider and the dialog refreshes
- **THEN** the active slider stays attached while the other controls refresh

#### Scenario: Record tutorial completion on an empty bitfield

- **WHEN** the caller sets a valid high flag on an empty closedInfoFrames value and then sets a low flag
- **THEN** both flags read back as set and adjacent unset flags remain clear

### Requirement: Roster dialogs and action bars use the current fixture state

Level 9 SHALL support roster and item popup callbacks on both clients and Forever gamepad action editing with optional pet and stance offsets.

#### Scenario: Exclude an existing group member

- **WHEN** the same character belongs to the group and the friends list
- **THEN** a search excluding group members omits that name from both sources

#### Scenario: Handle pending invitations in order

- **WHEN** a player declines the first of two confirmation dialogs
- **THEN** the next confirmation appears with its own ID and text

#### Scenario: Limit deferral to the disabled action

- **WHEN** the matching capture reports Club Finder disabled
- **THEN** the guild listing button is deferred and the guild invitation and autocomplete handlers stay in scope

#### Scenario: Reject an invalid slot

- **WHEN** the caller sets the first standard slot to 200 on Forever
- **THEN** standard page three ends at 283 and 284 lies outside the standard range

#### Scenario: Recover a failed move

- **WHEN** the destination rejects a gamepad action
- **THEN** the edit handler restores the previous slot contents

### Requirement: Shared controls reflect current client and owner state

Level 9 SHALL update unit indicators, menu owners, talent displays and group search controls from the supplied state on Era and Forever.

#### Scenario: Change the health warning

- **WHEN** a living player reaches 35 percent health with warnings enabled and no blocking overlay
- **THEN** the low health pulse starts and stops on recovery outside fullscreen combat

#### Scenario: Refresh a stance and a pet

- **WHEN** a stance becomes active and the pet attacks
- **THEN** the selected stance reflects the active form and the attack texture uses the client tint

#### Scenario: Reinitialize a menu

- **WHEN** a menu proxy requests a refresh
- **THEN** the owner and description refer to the same menu through response and close

#### Scenario: Filter group results

- **WHEN** a group search selection changes
- **THEN** the browse controls use the selected filters and current results

#### Scenario: Update a talent display

- **WHEN** an addon changes the active talent subtree or requests a purchase
- **THEN** the display uses the current tree and the configured confirmation path

### Requirement: Shared views and controls respond to layout and state changes

Level 9 SHALL preserve concrete view overrides and model shared control updates on both client tracks.

#### Scenario: Omit an abstract extent method

- **WHEN** a caller invokes the base list extent calculation without a concrete implementation
- **THEN** it receives the required implementation error

#### Scenario: Resize a button

- **WHEN** button width falls below the combined scaled end widths
- **THEN** the larger end shrinks first and both ends share the space once equal

#### Scenario: Refresh the map

- **WHEN** a map layer changes and its tiles finish loading
- **THEN** the layer updates its loading state and applies its current opacity

#### Scenario: Recycle a spell widget

- **WHEN** a spell widget returns to its pool
- **THEN** its update state and event registrations reset

### Requirement: Unit menu actions and widget rows follow current fixture state

Level 9 SHALL use current group, social and widget data to resolve menu choices and refresh rows on both client tracks.

#### Scenario: Demote a raid assistant

- **WHEN** a leader demotes an assistant with a main tank assignment through the raid menu
- **THEN** both the assistant and main tank flags clear on that member

#### Scenario: Opt out of loot

- **WHEN** a player chooses to pass on loot
- **THEN** the selection and menu title reflect the choice within that client

#### Scenario: Distinguish dungeon difficulty overrides

- **WHEN** the third dungeon button supplies its difficulty
- **THEN** Era returns 8 and Forever returns 23

#### Scenario: Compare raid difficulties

- **WHEN** the journal maps a selected difficulty to a base ID
- **THEN** the raid comparison matches that base ID and rejects a different one

#### Scenario: Refresh social controls

- **WHEN** a menu changes a mute setting
- **THEN** the control reflects its target and releases its event listeners when removed

#### Scenario: Recycle a widget row

- **WHEN** a texture and text row resets
- **THEN** pending effects from the previous contents are cleared

### Requirement: Shared native actions use current merchant, social and quest state

Level 9 SHALL resolve the supported actions from the current client fixture in both packaged and source-backed runs.

#### Scenario: Competing purchases require the same token

- **WHEN** two queued purchases each require the only token available
- **THEN** one purchase consumes the token and charges gold once

#### Scenario: Sell part of a stack

- **WHEN** a player sells a split stack from the cursor
- **THEN** only the split quantity enters buyback and the remaining quantity stays in the bag

#### Scenario: Select a friend

- **WHEN** a selected friend moves in the roster
- **THEN** selection follows the account ID

#### Scenario: Change channel permissions

- **WHEN** a channel owner grants moderator access to a member
- **THEN** the roster and local channel notices reflect the change

#### Scenario: Expire a task

- **WHEN** a timed task expires
- **THEN** it no longer supplies active task progress and zone data

### Requirement: Build-matched UI source bootstrap

The maintainer setup SHALL verify both pinned UI commits against the matching client builds, exercise native callbacks and keep source files local.

#### Scenario: Existing checkout differs

- **WHEN** a configured bootstrap checkout has changes or a different commit
- **THEN** setup stops without replacing that checkout

#### Scenario: Duplicate model

- **WHEN** the baseline comparison finds a new standalone model for an entry already supplied by the matching UI source
- **THEN** it names the entry and fails the comparison

#### Scenario: Shared help controls

- **WHEN** the matching UI source supplies the help tooltip mixin and external link dialog
- **THEN** level 9 binds the shared tooltip lifecycle and dispatches the original popup callbacks

### Requirement: Source-backed timer and outfit state

Level 9 SHALL bind the matching quest timer scripts when supplied and reflect current fixture slots in transmog lookups.

#### Scenario: Timer expiry

- **WHEN** the named frame processes a quest log update with one timed quest and that timer expires
- **THEN** the frame shows the remaining time and hides the expired row on update

#### Scenario: Illusion eligibility changes

- **WHEN** a Forever scenario removes main hand illusion eligibility and then resets the outfit
- **THEN** the lookup loses and regains that slot with either provider

### Requirement: Local catalog, faction and choice displays

Level 9 SHALL use available matching Blizzard Lua to fill missing shared catalog display callbacks and Forever faction and choice templates.

#### Scenario: Virtual currency display

- **WHEN** the catalog displays a virtual currency price and an original price
- **THEN** the shared formatter adds the currency icon to both prices

#### Scenario: Renown update

- **WHEN** an unlocked Forever faction gains a renown level above one
- **THEN** the stock handler waits one simulated second before showing its banner

#### Scenario: Choice variants

- **WHEN** different power options request artwork
- **THEN** each variant receives its own texture regions and the background style cycles by layout index

### Requirement: Shared tutorial class identity

With matching Forever UI source, level 9 SHALL build missing tutorial watchers with the existing class factory and retain their exported names.

#### Scenario: Watcher registration

- **WHEN** the dragonriding tutorial registers with its completion flag clear
- **THEN** the watcher is an instance of the shared tutorial base and registration starts it
- **AND** registration with the flag set adds no watcher

#### Scenario: Exported class alias

- **WHEN** an addon creates an empowered spell watcher by the client global name
- **THEN** it receives the original ability watcher even though the constructor name differs

### Requirement: Source-backed display controls

With matching local UI definitions, level 9 SHALL connect the named Forever mirror timer container and gamepad cursor to their scripts and template children.

#### Scenario: Timer capacity

- **WHEN** all three timer bars are in use
- **THEN** a fourth start is ignored and a new start can reuse a stopped bar

#### Scenario: Display change

- **WHEN** the active gamepad cursor receives a UI scale change
- **THEN** it recomputes its bounds and returns to their center

### Requirement: Template size inheritance and isolated settings definitions

Level 9 SHALL apply template dimensions to Lua-created frames before load scripts and keep failed client settings patches out of the live fixture.

#### Scenario: Inherited dimensions

- **WHEN** a derived template specifies only height and its base specifies both dimensions
- **THEN** a frame created in Lua uses the base width and derived height
- **AND** level 8 preserves its previous behavior

#### Scenario: Incomplete settings checkout

- **WHEN** a client settings patch lacks its base or fails after modifying a method
- **THEN** it changes neither the census fallback nor the last successful source definition

#### Scenario: Notification reuse

- **WHEN** a released large notification is acquired under another parent
- **THEN** it keeps the large template dimensions and uses only the new anchor

### Requirement: Forever display callbacks from source

With pinned Forever source enabled, the level 9 runner SHALL reuse Blizzard tutorial display, archaeology navigation, Maw highlight and tiered entrance sizing callbacks.

#### Scenario: Matching power reaches its stack limit

- **WHEN** a matching Maw buff already has the requested maximum stack count
- **THEN** the stock highlight callback leaves the hidden list hidden

### Requirement: Stock performance and visibility scripts

With pinned UI source enabled, level 9 SHALL load the client performance tooltip and the Forever splash, frame rate and mode scripts without registering splash menu handlers during loading.

#### Scenario: Detailed tooltip preference enabled

- **WHEN** showNewbieTips is set to 1
- **THEN** the Era performance callback selects the detailed tooltip and Forever selects the short tooltip

#### Scenario: Last mode exits

- **WHEN** the final active UI mode is cleared on Forever
- **THEN** the stock manager clears the roleset filters

### Requirement: Level 9 callback event delivery

The level 9 runner SHALL dispatch registered global and frame event callbacks under the script budget, respect unit filters and removal, and credit direct addon callbacks only after successful delivery.

#### Scenario: Stock global callback is removed

- **WHEN** a stock Event.RegisterCallback handle is unregistered
- **THEN** later deliveries skip that callback

#### Scenario: Unit mismatch

- **WHEN** a player-only callback receives a target event
- **THEN** the runner skips that callback and credits no delivery for it

### Requirement: Level 9 character UI actions

The level 9 runner SHALL maintain repair mode on an open repair vendor, deliver enabled unseen tutorial requests, and apply release and revival restrictions to seeded deaths.

#### Scenario: Release suppression expires

- **WHEN** the suppression duration elapses before the release timer
- **THEN** the timer continues and the expired effect no longer blocks release

#### Scenario: Closed merchant

- **WHEN** the player closes a repair vendor
- **THEN** the old repair mode is inactive

#### Scenario: Tutorial already flagged

- **WHEN** a flagged tutorial is requested again before reset
- **THEN** no duplicate tutorial event fires

### Requirement: Forever Escape registration

With pinned source enabled on Forever, the runner SHALL use Blizzard's Escape handler registry.

#### Scenario: First handler claims Escape

- **WHEN** a higher priority handler returns true
- **THEN** later handlers do not run

### Requirement: Census-scoped Lua library extensions

Level 9 SHALL install client-listed library extensions before stock scripts load and keep the host allocation helper private.

#### Scenario: Sparse table on Forever

- **WHEN** table.getcountinfo inspects a table with keys 1, 7 and a string
- **THEN** it returns 3 entries, 2 positive integer keys and a maximum positive key of 7

#### Scenario: Literal substring on Forever

- **WHEN** string.contains searches for a period in a string of letters
- **THEN** it returns false

#### Scenario: Extrapolation on Forever

- **WHEN** math.remap maps 15 from the range 0 through 10 to 20 through 30
- **THEN** it returns 35

### Requirement: Simulated camera and input state

Level 9 SHALL update camera movement using elapsed simulated time, preserve saved views during a run, and distinguish automatic gamepad cursor requests from explicit changes.

#### Scenario: Mid-motion speed change

- **WHEN** an addon changes camera zoom speed during movement
- **THEN** only subsequent elapsed time uses the new speed

### Requirement: Item, cursor and macro queries

Level 9 SHALL derive paper doll flags, equipment candidates, cursor type and macro bodies from current fixture state.

#### Scenario: Switching cursor types

- **WHEN** a money pickup replaces a cleared macro cursor
- **THEN** the money query succeeds and the macro query returns false

#### Scenario: Equipment flyout

- **WHEN** a bag contains a compatible ring
- **THEN** its packed location maps to the item link for either ring slot

### Requirement: Forever dungeon and raid finder state

Level 9 on Forever SHALL track selection, active queues, selected roles, role checks and dungeon details against the shared catalog while retaining single-queue fixtures.

#### Scenario: Multiple active categories

- **WHEN** a character leaves the dungeon queue while a raid queue remains active
- **THEN** only the raid queue remains visible in queue queries

#### Scenario: Joining a locked dungeon

- **WHEN** a locked dungeon is selected for a queue
- **THEN** the simulation excludes it from active membership

#### Scenario: Distinct role checks

- **WHEN** a new role check replaces an active check and is then removed
- **THEN** the runner delivers show, update and hide events in that order

#### Scenario: Dungeon rewards and encounters

- **WHEN** a dungeon has shortage items and completed encounters
- **THEN** its shortage links use the selected item indices and completed encounters count toward progress

### Requirement: Forever popup notifications
The level 9 harness SHALL reuse the selected callback registry for Forever popup events and preserve existing implementations.

#### Scenario: A dialog opens and closes
- **WHEN** a listener observes a Forever static popup
- **THEN** it receives the dialog after show handling and after hide cleanup in that order

### Requirement: Disabled guild actions
The inventory SHALL retain raw entries and defer guild actions only when the corresponding feature is measured disabled.

#### Scenario: Guild trade skills are disabled
- **WHEN** the client reports guild trade skills disabled
- **THEN** the active inventory excludes the six profession actions and retains recipe queries and roster reads

#### Scenario: Guild banking is disabled
- **WHEN** the client reports guild banking disabled
- **THEN** the active inventory excludes BuyGuildBankTab and retains bank reads

### Requirement: Generated function aliases and active gap reports
The inventory SHALL identify copied generated stubs by function identity and report active gaps by reason and API category.

#### Scenario: A template references a generated global
- **WHEN** a template stores a generated stub under a different path
- **THEN** the probe reports a stub with its original name and awards no behavior credit

#### Scenario: Empty functions appear in an inventory
- **WHEN** an inventory includes client hooks, other empty Blizzard functions, typed defaults and stubs
- **THEN** active gap totals separate those groups and exclude deferred, modeled and measured rows

### Requirement: Load isolated combat log menu definitions
The source-enabled level 9 loader SHALL connect the client combat log menus to existing filters without executing combat log startup.

#### Scenario: A menu changes the selected filter
- **WHEN** a test selects a filter and toggles a message type through the stock menus
- **THEN** the selected filter and its event list reflect those actions on both clients

#### Scenario: An incomplete menu section
- **WHEN** the expected section boundary is absent
- **THEN** the loader skips that file and keeps existing handlers

### Requirement: In-game source initialization
The level 9 source loader SHALL use the in-game context during both source passes and preserve the captured settings registry.

#### Scenario: An addon loads before login
- **WHEN** startup code queries the generated glue-screen flag
- **THEN** it receives false and the empty in-game addon dialog hook earns no behavior credit

#### Scenario: Source initializes settings
- **WHEN** the harness installs settings definitions and fires the two startup events
- **THEN** the captured registrant slots remain present and a fresh registrar signals readiness once

#### Scenario: Player model pans
- **WHEN** a model uses the player present at UI initialization
- **THEN** Blizzard's camera update uses that character's bounds and a later character change can still use the offline pan calculation

### Requirement: Source-backed action bar and binding settings
The level 9 loader SHALL use the stock action bar settings overrides and character binding confirmation when their complete source sections are available.

#### Scenario: Action bar writes precede the server mirror
- **WHEN** two bars change ten seconds apart before the simulated server responds
- **THEN** both changes survive settlement and a write more than ten seconds later uses the latest server state

#### Scenario: Character bindings are active
- **WHEN** a test registers the binding proxy and opens the confirmation
- **THEN** Cancel preserves the character set and Accept selects the account set

#### Scenario: A settings boundary is absent
- **WHEN** either file lacks the expected end of its definition section
- **THEN** that file is skipped without running registration or startup code

### Requirement: Addon performance message fixtures
Level 9 SHALL accept a profiler message on the player and expose a copy through the engine query. With source enabled, the runner SHALL use the stock warning logic and callbacks.

#### Scenario: No warning
- **WHEN** no message is supplied or profiling is disabled
- **THEN** the query returns no values and the profiler schedules no new polling

#### Scenario: Repeated warning in combat
- **WHEN** a message remains pending during combat and the clock reaches the next poll outside combat
- **THEN** the client marks the affected addon and displays the message type once per session

#### Scenario: Warning confirmation
- **WHEN** a test accepts an addon-specific warning
- **THEN** the simulated client receives the named disable and reload requests

#### Scenario: Invalid message
- **WHEN** a message is missing a required field or has an invalid type or metric
- **THEN** the fixture rejects the update and preserves the previous player state

### Requirement: Stock asynchronous requests
Level 9 with matching UI source SHALL support the stock asynchronous request factory through simulated events and timers.

#### Scenario: A request stops
- **WHEN** a request completes, expires or is cancelled
- **THEN** it ignores further response events and cannot time out again until restarted

### Requirement: Isolated legacy API providers
The loader SHALL evaluate the selected compatibility files under their own startup conditions and fill only unresolved census globals.

#### Scenario: A legacy alias points to an existing namespace function
- **WHEN** no provider already answers the global and the alias target has an installed provider
- **THEN** the alias uses the target function and its coverage classification

#### Scenario: A file fails or a target is a stub
- **WHEN** the script fails or copies an unresolved function
- **THEN** the failed script exports nothing and the unresolved alias gains no behavior credit

### Requirement: Classic player report dialog
With matching Era source, level 9 SHALL use Blizzard's player report mixin on the hidden report frame.

#### Scenario: Location becomes invalid
- **WHEN** the player confirms a report after the location becomes invalid
- **THEN** the offline report call receives a nil location and the entered comment and the dialog closes

#### Scenario: Cancel report
- **WHEN** the player cancels
- **THEN** the dialog closes without a report call

### Requirement: Voice transcription window initialization
On both clients level 9 SHALL bind the named chat prompt before the Blizzard voice script initializes and route registered events through the chat frame with matching source.

#### Scenario: Voice mute status changes
- **WHEN** speak for me is active and the runner delivers a mute change
- **THEN** the voice window updates the prompt and disables activation while muted
- **AND** unmuting restores the speech prompt and activation

### Requirement: Inventory work and source regression checks
The inventory SHALL exclude confirmed hooks from unresolved work while retaining them in strict coverage gaps. The trusted source comparison SHALL reject individual coverage losses and changed confirmed hooks.

#### Scenario: Empty body without confirmed intent
- **WHEN** a loaded empty function has no confirmed hook classification
- **THEN** the report includes it in unresolved work and counts it separately for review

#### Scenario: A different method improves
- **WHEN** a confirmed hook loses its classification or a modeled method becomes a stub while another method improves
- **THEN** the trusted source comparison fails

### Requirement: Shared control callback hooks
The runner SHALL preserve confirmed empty control hooks across packaged and source-enabled runs and report direct hook calls as defaults.

#### Scenario: A unit menu inherits an empty click method
- **WHEN** the captured checkbox entry shares the base click function in the matching UI tree
- **THEN** calling the inherited hook returns no values and records the child path as defaulted

#### Scenario: A child implements a method
- **WHEN** a scroll view defines its own drag behavior
- **THEN** the base drag hook classification does not replace the override

### Requirement: Tutorial registration independent of the vendor
Level 9 SHALL keep account and character tutorial flags independent and load Forever registration from matching source without activating the vendor.

#### Scenario: Completed and open tutorials
- **WHEN** only the journal introduction remains open and the Trading Post is unavailable
- **THEN** registration adds the journal watcher and skips completed watchers
- **AND** stopping the watcher removes its tab callback

#### Scenario: Fresh account state
- **WHEN** either client sets and clears bit 32 in an empty account field
- **THEN** the account flag follows those writes and character flags stay unchanged

### Requirement: Public slash callback resolution
Level 9 SHALL resolve reviewed public slash commands with captured aliases from successfully loaded stock files only when the existing provider is a census stub.

#### Scenario: Failed registration
- **WHEN** the registry fails or a command file fails after assigning a handler
- **THEN** no partial command from that file reaches the test

#### Scenario: Favorite pet command
- **WHEN** an offline test summons the only eligible favorite without arguments and dismisses it
- **THEN** the pet journal first reports the favorite and then no summoned pet

### Requirement: Captured settings callbacks
With matching source and registration order, level 9 SHALL populate the captured non-Mac settings callback slots without invoking them during load.

#### Scenario: Explicit registration
- **WHEN** a test invokes the slots in order
- **THEN** stock action bar settings use the public override table and nameplate stacking updates the live CVar
- **AND** the registrar continues to call new registrants immediately

#### Scenario: Callback source mismatch
- **WHEN** two files supply the expected number of callbacks but both callbacks originate from one file
- **THEN** the loader preserves the original slots

### Requirement: Reviewed source popup callbacks

Level 9 SHALL record direct calls to reviewed empty Blizzard popup callbacks as defaults under their full path and retain their return count.

#### Scenario: Empty popup cancel callback

- **WHEN** addon code calls the empty nonrefundable purchase cancel callback from Blizzard source
- **THEN** it returns no values and records a default for the dialog's OnCancel path

#### Scenario: Changed callback

- **WHEN** the installed dialog defines a nonempty callback at a reviewed path
- **THEN** the observer leaves the callback intact and does not classify it as an empty hook

### Requirement: Level 9 profiler calls

The harness SHALL execute measured callbacks with supplied arguments and return a result before all callback returns, including nils.

#### Scenario: Nested markers

- **WHEN** an inner measured callback records an event
- **THEN** each active measurement receives a separate snapshot relative to its own start with ticks at the reported frequency

#### Scenario: Callback failure

- **WHEN** a measured callback raises an error
- **THEN** the harness removes the failed measurement and propagates the error without ending the enclosing measurement

#### Scenario: Blizzard benchmark

- **WHEN** the stock benchmark runs a derived iteration callback
- **THEN** each iteration executes once and its measurement is available to the benchmark

### Requirement: Category and loot ownership queries

Level 9 SHALL use the active group for offline membership and explicit master looter selection.

#### Scenario: Other party category

- **WHEN** an instance group has a disconnected member
- **THEN** the active group query returns true and the home party query returns false

#### Scenario: Promotion changes raid order

- **WHEN** leadership changes after selecting the local player as loot master
- **THEN** IsMasterLooter remains true and the raid roster master flag follows the player to the new index

#### Scenario: Legacy roster flags

- **WHEN** an older fixture supplies a member masterLooter flag without a loot method
- **THEN** GetRaidRosterInfo retains the supplied flag

### Requirement: Explicit mixin extension declarations

The source-backed level 9 runner SHALL recognize reviewed override instructions only for empty methods whose installed definition matches the indexed source and line.

#### Scenario: Inherited declaration

- **WHEN** a derived mixin inherits an explicitly documented empty extension method
- **THEN** direct calls remain defaults and the inventory recognizes the extension point even after a cached reload

#### Scenario: Replacement or return value

- **WHEN** another source replaces an extension method with an unmarked placeholder or the marked method returns a value
- **THEN** the original annotation does not classify the installed method as an empty extension point

### Requirement: Specialization lookups from active and captured data

Level 9 SHALL distinguish specialization IDs from tab indices and use the client's role enumeration.

#### Scenario: Replacing talent tabs

- **WHEN** a fixture replaces a tab with the same ID and a new name and role
- **THEN** queries by ID use the replacement and role enum queries by index follow the current tab

#### Scenario: Captured fallback

- **WHEN** the active tabs lack an ID
- **THEN** the model may use a matching ID from the current client build's specialization returns and shall not expose a redacted name or infer an enum for NONE

### Requirement: Simulated display options

Level 9 SHALL keep automatic UI scale, screen density and monitor settings independent on both clients.

#### Scenario: Manual UI scale

- **WHEN** an addon uses the stock default scale helper with a manual UI scale active
- **THEN** the helper applies its bounds to the automatic scale derived from physical height

#### Scenario: Primary display selector

- **WHEN** a test supplies named monitors and marks the second display primary
- **THEN** the menu includes the automatic selector and both displays and monitor ID 0 uses the primary modes unless an explicit ID 0 fixture exists

#### Scenario: Display capabilities

- **WHEN** video state supplies a density multiplier and outline capability
- **THEN** the global queries reflect those values and replacing video state removes the old values

### Requirement: Modified click enumeration and Meta keys

Level 9 SHALL enumerate the selected client's modified click declarations independently of binding overrides.

#### Scenario: Client XML

- **WHEN** a source tree provides Vanilla and Camelot modified clicks
- **THEN** each client uses its own declaration order and defaults and ignores commented entries

#### Scenario: Rebinding

- **WHEN** an addon changes a modified click key
- **THEN** its enumeration index remains stable and a fresh run retains the original default

#### Scenario: Held Meta keys

- **WHEN** a fixture holds either left or right Meta
- **THEN** that side, the aggregate Meta query and a META modified click are active until the fixture releases the key

### Requirement: Level 9 totem lifetimes

The simulator SHALL use the active totem record for remaining time, dismissal and offline targeting.

#### Scenario: Timed restricted totem

- **WHEN** a positive duration expires on a totem that cannot be dismissed
- **THEN** the timer removes the totem and publishes one slot update even though manual dismissal did nothing

#### Scenario: Replaced slot

- **WHEN** the old timer fires after slot replacement
- **THEN** it leaves the new totem, target and remaining duration unchanged

#### Scenario: Removal of the active target

- **WHEN** a targeted totem is dismissed
- **THEN** the simulated target clears and the slot capacity and multicast choices remain available

### Requirement: Raid difficulty selection

Level 9 SHALL support distinct legacy raid preferences, preserve recorded idle answers and restrict changes by active instance and group state.

#### Scenario: Stock legacy size selection

- **WHEN** the loaded raid menu chooses a 25-player size with heroic difficulty
- **THEN** it selects legacy ID 6 and the normalized size is 4

#### Scenario: Cooldown and authorization

- **WHEN** a nonleader or a player on cooldown requests a new difficulty
- **THEN** the difficulty stays unchanged and no change event fires

#### Scenario: Allowed dynamic transition

- **WHEN** an eligible player selects an allowed new difficulty in a dynamic instance
- **THEN** the instance reflects the new selection and emits one change event

### Requirement: Forever cooldown option inheritance

The level 9 runner SHALL load shared settings before the cooldown viewer when both are present in the Forever source tree.

#### Scenario: An option loses its new tag

- **WHEN** a tab or category clears its tag after positioning its badge
- **THEN** the stock checker hides the badge
- **AND** the tab uses TOPRIGHT and the category uses LEFT for the anchor

### Requirement: Stock popup inheritance for radial flyouts

The level 9 source loader SHALL load Blizzard_Flyout before gamepad action bars when both are available.

#### Scenario: A Forever radial popup changes direction

- **WHEN** the owner of a radial or spell flyout changes direction from right to up
- **THEN** the popup reports vertical orientation and retains the owner and cross-axis size
- **AND** setting the border color updates all four regions
- **AND** closing the popup delegates to its owner

### Requirement: Tutorial cues from Forever UI source

The level 9 runner SHALL load the Forever tutorial pointer and effects scripts when present and wire their captured frames.

#### Scenario: A pointer slot is reused

- **WHEN** a pointer is hidden before its delayed arrow starts and its frame is reused for a different direction
- **THEN** only the new direction starts a second arrow after half a second

#### Scenario: A quest glow and drag cue are active

- **WHEN** a quest button is highlighted twice and the drag destination moves
- **THEN** the button retains one active glow and the drag translation follows the new scaled destination

### Requirement: Translation offsets

Level 9 translation animations SHALL retain both offset coordinates independently.

#### Scenario: Replay after updating one translation

- **WHEN** one of two translations receives new offsets before replay
- **THEN** each translation reports its own latest coordinates

### Requirement: Multiline Blizzard table assignments

The level 9 source index SHALL recognize global and member assignments whose value starts on the next line.

#### Scenario: A file assigns tables across lines

- **WHEN** a top-level name or member ends a line with a single assignment operator
- **THEN** the index records its owner and excludes local declarations and comparisons

### Requirement: Forever character sidebar aliases

The source loader SHALL share Forever sidebar callbacks with the named tabs when the source tables match and all captured callbacks are still generated.

#### Scenario: Character gains a pet

- **WHEN** a pet becomes available
- **THEN** the named pet tab and the fourth sidebar row share an active tab
- **AND** the portrait callback ignores updates for other units

#### Scenario: An existing provider owns a row callback

- **WHEN** the loader finds a custom callback or a different source table
- **THEN** it preserves the row and gives no source credit for its generated methods

### Requirement: Verified settings control methods

The level 9 source loader SHALL reuse the validated settings scripts for the nameplate tutorial, raid preview and arachnophobia checkbox mixins on both clients.

#### Scenario: A preview is created after settings load

- **WHEN** the settings registration order and origins match the client and a raid preview is created
- **THEN** the preview binds its compact frame to the player

#### Scenario: A method has a different owner

- **WHEN** another file defines a method or an existing provider owns it
- **THEN** the loader preserves the current method

#### Scenario: Settings registration order is invalid

- **WHEN** two callbacks come from one script in place of two expected scripts
- **THEN** the loader leaves the settings control mixins unchanged

### Requirement: Grouped extension declarations

The source loader SHALL recognize explicitly declared groups of empty extension methods only within a contiguous sequence on the same owner.

#### Scenario: A child implements one callback

- **WHEN** a child overrides a grouped empty callback and inherits another
- **THEN** the inherited empty callback remains a confirmed hook and the implemented callback keeps its behavior

#### Scenario: The declaration ends

- **WHEN** a method with an implementation or a new owner interrupts a group
- **THEN** the declaration gives no hook status to subsequent empty methods

### Requirement: Level 9 world and session state

The level 9 runner SHALL distinguish login from world entry and expose session duration in virtual seconds.

#### Scenario: A player travels

- **WHEN** a group logs in, enters the world, leaves and enters again
- **THEN** IsPlayerInWorld is false at login and departure and true during both entry handlers

#### Scenario: Elapsed time survives reload

- **WHEN** the UI reloads after three virtual seconds
- **THEN** GetSessionTime returns three during the new load and continues advancing
- **AND** the next independent group starts at zero

### Requirement: Timed aura power bars

Level 9 SHALL expose active power bar timers in aura order for units with explicitly tagged timed auras.

#### Scenario: A timer expires

- **WHEN** a tagged aura reaches its deadline
- **THEN** the runner removes the expired rows before notifying the unit
- **AND** the remaining indices, timer count and texture queries agree
- **AND** a query past the last row returns no values

#### Scenario: A timed aura is replaced

- **WHEN** a replacement uses the same ID and a later deadline
- **THEN** the previous deadline cannot remove the new aura or emit a timer update

#### Scenario: An ordinary aura lacks a bar

- **WHEN** the aura has no powerBarID
- **THEN** it contributes no power timer and retains its existing behavior

### Requirement: Virtual vehicle seats

The level 9 runner SHALL use explicit vehicle seat records and optional indicator positions for seat queries and simulated passenger changes.

#### Scenario: A passenger changes seats

- **WHEN** the current seat allows switching and the player moves to an available permitted seat
- **THEN** the new occupancy is visible to passenger change listeners
- **AND** an occupied or blocked destination leaves the seating unchanged

#### Scenario: An indicator uses a different display order

- **WHEN** an indicator position references the second seat
- **THEN** it resolves to that virtual index and the provided normalized coordinates

#### Scenario: Invalid indicator data

- **WHEN** an indicator references a missing seat
- **THEN** validation fails before replacing the player state

### Requirement: Optional action bar startup
Level 9 SHALL start the seven optional action bars hidden at their XML dimensions and check layout initialization independently of visibility.

#### Scenario: A bar appears before layout selection
- **WHEN** an optional bar is shown before it has system information
- **THEN** it remains uninitialized and managed positioning can run without a selected layout

### Requirement: Class role suggestions
Level 9 SHALL resolve optional LFG class suggestions from unit identity and keep menu visibility, soft suggestions and queue selection independent.

#### Scenario: A menu permits additional roles
- **WHEN** a class has only healer and damage suggestions and soft suggestions are enabled
- **THEN** the tank choice is enabled and the unit role tuple remains false, true, true

#### Scenario: A unit cannot be resolved
- **WHEN** the unit or its class suggestions are missing
- **THEN** the available roles query returns no values

### Requirement: Temporary enchant cancellation
Level 9 SHALL cancel only the selected temporary enchantment and preserve other slots and unrelated types.

#### Scenario: Era legacy index
- **WHEN** a scenario cancels index two
- **THEN** the off-hand enchantment clears independently of main hand and ranged slots

#### Scenario: Forever stock fallback
- **WHEN** the matching compatibility source is enabled and the same item carries an imbue and a temporary enchantment
- **THEN** the legacy wrapper removes the preferred imbue and the getter reports the remaining temporary enchantment

#### Scenario: Forever explicit cancellation
- **WHEN** a scenario requests a specific temporary enchantment type through C_Spell
- **THEN** the matching weapon loses only that type

### Requirement: Late stock mixin methods
Level 9 SHALL use nonempty methods from late Blizzard mixins over unmodeled default methods and preserve existing measured and behavioral providers.

#### Scenario: Scroll text changes after scrolling
- **WHEN** an addon changes the text in a source-backed scrolling font template
- **THEN** the XML font container resizes to the text and the scroll position returns to the start

#### Scenario: Settings and health bar initialization
- **WHEN** stock settings lists or Forever tooltip unit health bars load
- **THEN** the list receives its linear view and the health bar uses the range from zero to one

### Requirement: Stock scroll child identity
Level 9 SHALL instantiate the captured ScrollChild hierarchy before template initialization.

#### Scenario: Input scroll frame startup
- **WHEN** the input scroll frame template loads
- **THEN** the edit box is the scroll child and owns its instructions font string

#### Scenario: UI bootstrap failure
- **WHEN** the client records a template startup error during UI source setup
- **THEN** setup fails before generating inventories

### Requirement: Reproducible stock template metadata
Level 9 SHALL use the matching stock XML timing, edit history and texture part data and preserve earlier levels during extraction.

#### Scenario: Stock templates are regenerated
- **WHEN** the pinned trees are processed for both clients
- **THEN** the Era group display retains the Vanilla comment and texture parts retain their declared atlases

#### Scenario: Committed metadata drifts
- **WHEN** UI source setup regenerates a different template slice
- **THEN** setup reports the difference without writing the committed file

### Requirement: Pet action slot simulation
Level 9 SHALL resolve usable pet actions independently from player action slots and maintain a distinct pet cast and target.

#### Scenario: Mapped autocast
- **WHEN** a scenario toggles an eligible pet slot
- **THEN** both the pet slot and a regular action mapped to it reflect the same autocast state

#### Scenario: Pet target persists
- **WHEN** the pet selects a hostile focus and the player changes focus
- **THEN** the pet retains its selected unit until its order changes

#### Scenario: Pet cooldown and replacement
- **WHEN** a timed pet spell becomes available and the pet is replaced during its cast
- **THEN** the replacement has no inherited cast and player casting remains independent

### Requirement: Forever managed frame visibility
Level 9 on Forever SHALL store the visibility for each frame type before delivering the corresponding frame manager update.

#### Scenario: A frame joins after an update
- **WHEN** the stock manager registers a frame after its type was shown
- **THEN** the new frame receives the current visibility and a full refresh preserves it

#### Scenario: An addon queries visibility during an event
- **WHEN** the scenario delivers a frame manager update
- **THEN** the listener reads the supplied visibility with or without local Blizzard UI source

### Requirement: Stock aura dependencies and native interaction state
At level 9 the runner SHALL resolve Forever aura tooltip dependencies before loading aura buttons and SHALL use the current petition and questgiver fixtures for native interaction calls on both clients.

#### Scenario: Aura tooltip routing
- **WHEN** Forever stock buttons display ordinary and private auras
- **THEN** each tooltip receives the unit and aura identifier for that button

#### Scenario: Sign and rename
- **WHEN** an eligible player signs a guild petition
- **THEN** the next refresh shows one additional signature and disables signing
- **AND** only the owner can rename the petition

#### Scenario: Close the petition
- **WHEN** the player closes a petition twice
- **THEN** no petition or signature rows remain active

#### Scenario: Questgiver selection
- **WHEN** the questgiver offers a quest different from the selected log entry
- **THEN** objective text, honor and title queries reflect the offered quest

### Requirement: Dungeon finder restrictions
At level 9 both clients SHALL expose dungeon eligibility, member lock reasons and role availability from the active group and dungeon scenario.

#### Scenario: Another member blocks the group
- **WHEN** only a party member has a lock for the dungeon
- **THEN** the group cannot join but the player remains eligible
- **AND** the player occupies the first lock row regardless of leadership

#### Scenario: Selected dungeons restrict a role
- **WHEN** some selected slots restrict a role
- **THEN** the role remains available with a warning until every selected slot restricts it
- **AND** invite queries return distinct numeric reasons while dungeon queries return copied reason records

#### Scenario: End the role check
- **WHEN** an active role check is cleared
- **THEN** the client sends one hide event and removes the selected slots

### Requirement: Unit and settings state
At level 9 both clients SHALL resolve unit display flags, helm and cloak preferences and chat device queries from current scenario state.

#### Scenario: Replace or remove units
- **WHEN** a roster member, target, pet or nameplate disappears or is replaced
- **THEN** its former display flags no longer apply
- **AND** vehicle display flags require a vehicle

#### Scenario: Change equipment preferences
- **WHEN** a test hides the helm
- **THEN** the cloak preference remains unchanged
- **AND** character reset restores both defaults

#### Scenario: Enumerate chat devices
- **WHEN** a fixture supplies input and output drivers
- **THEN** each chat list reports its own count and zero-based names
- **AND** out-of-range lookups return nil

### Requirement: Equipped item requests
At level 9 the runner SHALL record equipped item use requests in the existing item request list.

#### Scenario: Use an occupied slot
- **WHEN** a command requests an equipped item with an optional target
- **THEN** the list records its slot, item ID and target and preserves the equipment

#### Scenario: Use an empty slot
- **WHEN** the slot is empty
- **THEN** the list remains unchanged

### Requirement: Native state for loaded gameplay callbacks
The level 9 runner SHALL supply movie, account, aura and stance queries from current scenario records and record eligible toy and occupied action requests.

#### Scenario: Movie progress and playback
- **WHEN** a movie preload is canceled
- **THEN** the progress flag clears without losing downloaded bytes
- **AND** stopping an opening cinematic preserves an active movie summary

#### Scenario: Local identity
- **WHEN** a character GUID belongs to a seeded local game account
- **THEN** it identifies the local account without becoming a Battle.net account GUID

#### Scenario: Filtered aura cancellation
- **WHEN** a noncancelable buff precedes a removable buff in the filtered list
- **THEN** canceling the first index leaves both buffs intact

#### Scenario: Change stance
- **WHEN** the requested stance is available and off cooldown
- **THEN** its index, ID and active flag agree and the change emits a form update

#### Scenario: Action requests
- **WHEN** a test requests an owned usable toy or an occupied action slot
- **THEN** the request is recorded without executing protected clicks
- **AND** an empty slot or unavailable toy adds no request

### Requirement: Local request and recovery transitions
Level 9 SHALL resolve spirit healer, mail, duel and exit requests from current scenario state on both clients.

#### Scenario: Healer wave
- **WHEN** a ghost accepts an available wave
- **THEN** only the current pending acceptance can revive the ghost
- **AND** cancellation, expiration or player replacement invalidates stale requests

#### Scenario: Zone exit
- **WHEN** a scenario permits resurrection and supplies an exit destination
- **THEN** leaving the zone restores the ghost and selects that destination

#### Scenario: Draft clear
- **WHEN** there is insufficient space for all staged bag attachments
- **THEN** clearing the draft leaves the draft and bags unchanged

#### Scenario: Peer invitation
- **WHEN** a scenario supplies a duel request and the player accepts then forfeits
- **THEN** the request clears and a single finish event fires

#### Scenario: Exit cancellation
- **WHEN** a cancellation callback requests cancellation again
- **THEN** only one cancellation event fires and the offline session stays active

### Requirement: Queue status and targeting from scenario state

At level 9 the runner SHALL expose queue, proposal, ready check, battlefield and target eligibility state on each client that supplies the relevant API.

#### Scenario: Party travel

- **WHEN** an eligible LFG party requests travel
- **THEN** the request leaves the current instance unchanged until a scenario update

#### Scenario: Battlefield port

- **WHEN** the player accepts an unexpired confirmed battlefield slot
- **THEN** only that slot becomes active and the runner signals its status change

#### Scenario: Target eligibility

- **WHEN** a unit is hidden or a pending trade enchant is cleared
- **THEN** the respective raid or item target query returns false

### Requirement: Player conditions and shared action state

The level 9 runner SHALL use current scenario state for control, player warnings, attack buttons, channel invitations and indexed battlefield scores.

#### Scenario: Playtime warning

- **WHEN** the player snapshot changes from partial to exhausted playtime
- **THEN** the partial flag clears and the exhausted warning uses the supplied rest minutes

#### Scenario: Stop attack

- **WHEN** an attack stops
- **THEN** the registered attack buttons clear without changing unrelated repeating actions

#### Scenario: Channel invite response

- **WHEN** the player declines or joins one invited channel
- **THEN** pending invites for other channels remain intact

#### Scenario: Score tab selection

- **WHEN** a faction tab filters the scoreboard
- **THEN** indexed score and stat queries use the same filtered row

### Requirement: Load-on-demand bootstrap scope

With matching Forever UI source the runner SHALL load the reviewed bootstrap scripts without starting their panel bodies.

#### Scenario: Mixed TOC

- **WHEN** a reviewed bootstrap addon lists tagged scripts, excluded files and ordinary panel files
- **THEN** only the tagged entries allowed for the active game enter the source index

#### Scenario: Missing macro addon

- **WHEN** the macro panel load request fails
- **THEN** the stock entry point leaves the panel closed

#### Scenario: Tray layout

- **WHEN** stock status frames change visibility
- **THEN** the tallest participating frame offsets default buffs and custom positions stay fixed

### Requirement: Binding and client state transitions

At level 9 the runner SHALL expose movement, current input device, occupied vehicle seats and raid profile edits through their existing state providers.

#### Scenario: Overlapping controls

- **WHEN** one moving direction stops while another remains held
- **THEN** movement stays active and the stop event waits for the final release

#### Scenario: Vehicle seat change

- **WHEN** a permitted seat change skips an occupied seat
- **THEN** the prior occupant stays in place and the new controls apply before the passenger event

#### Scenario: Raid profile rollback

- **WHEN** a saved profile copy is restored
- **THEN** its options and position revert without changing other profiles

### Requirement: Bulk gap evidence

The UI source report SHALL preserve unresolved entries and distinguish loaded Lua callers, binding scripts and source definition candidates without changing coverage credit.

#### Scenario: Script outside the loaded file set

- **WHEN** a binding calls an unresolved name defined only in an unloaded file
- **THEN** the report retains both the binding and the candidate definition and the entry remains unresolved

### Requirement: Character sheet and interaction feedback

Level 9 SHALL read statistics and interaction feedback from current character state.

#### Scenario: Restricted statistics
- **WHEN** Forever restricts statistics
- **THEN** each restricted attack power result is secret and health regeneration stays readable

#### Scenario: Macro feedback
- **WHEN** a macro receives an explicit feedback association
- **THEN** its query reflects the association without running the macro

#### Scenario: Filtered recipes
- **WHEN** Era filters hide recipes above a selected recipe
- **THEN** selection follows the same visible recipe

#### Scenario: Charter purchase
- **WHEN** an eligible character buys a charter at a configured registrar with sufficient money and space
- **THEN** the bag receives the named charter and the balance decreases by the price

### Requirement: World bindings and offer state

Level 9 SHALL keep world input, pending targets, merchant projections and current quest offers consistent with their respective fixtures.

#### Scenario: Overlapping movement
- **WHEN** a swimmer releases ascend while holding descend
- **THEN** movement remains active until the last motion key is released

#### Scenario: Merchant filtering
- **WHEN** a Forever filter hides a row
- **THEN** visible item queries and purchases refer to the same remaining rows

#### Scenario: Offer reward selection
- **WHEN** the active offer differs from the selected log entry
- **THEN** the offer reads its own rewards

#### Scenario: Pending target rejection
- **WHEN** an item or quest fails the pending spell target check
- **THEN** the pending spell remains available

### Requirement: Guarded panel loading and social responses

Level 9 SHALL respect stock panel load results and keep local responses consistent with current social state.

#### Scenario: Unavailable panels
- **WHEN** Forever inspection, barber or player choice loading fails
- **THEN** the corresponding stock entry point does not display its panel

#### Scenario: In-game narration
- **WHEN** the stock narration manager initializes in the addon environment
- **THEN** screen narration remains inactive

#### Scenario: Guild invitation
- **WHEN** an eligible player accepts a pending invitation
- **THEN** membership reflects the invited guild and the invitation is consumed

#### Scenario: Trade partner
- **WHEN** an eligible nearby partner accepts the simulated trade
- **THEN** the NPC unit identifies the partner while the offer is open

#### Scenario: Vote already cast
- **WHEN** the player repeats a vote on the same active removal proposal
- **THEN** the vote counters remain unchanged

### Requirement: Location and talent choice consistency

Level 9 SHALL preserve current item lookups and stock talent choice art across simulator updates.

#### Scenario: A bag slot changes contents
- **WHEN** items move through an empty slot and exchange locations
- **THEN** each location reports the new occupant's binding and scrapping eligibility and each GUID follows its item

#### Scenario: A large circular talent choice opens
- **WHEN** the selection frame creates choices without the stock art table
- **THEN** each choice can resolve its large circle border and spend font during the first visual update

### Requirement: Stock hover driver

Level 9 SHALL preserve scalar positions in scrubbed results and route frame auto-hide registrations to the available Blizzard hover driver.

#### Scenario: Non-scalar and secret arguments
- **WHEN** a caller scrubs mixed arguments
- **THEN** public booleans, numbers and strings keep their positions and every other position returns nil

#### Scenario: Child hover and timeout
- **WHEN** frame updates run and the pointer leaves the registered parent and child bounds past the configured delay
- **THEN** the stock driver hides the parent and marks it statehidden

#### Scenario: Cancelled registration
- **WHEN** a handle unregisters a pending auto-hide
- **THEN** the outstanding timeout cannot hide the frame

### Requirement: Client catalog and runtime queries

Level 9 SHALL use the selected client catalog and current session state for template, widget and runtime queries.

#### Scenario: Addon XML registration
- **WHEN** an addon defines a virtual template
- **THEN** the template list includes it once and caller edits cannot mutate the census

#### Scenario: Named frame alias
- **WHEN** a global references a frame with a different name
- **THEN** a first click lookup does not cache the alias

#### Scenario: Display profile
- **WHEN** the selected monitor has different windowed and fullscreen dimensions
- **THEN** resolution selection uses the current mode and scaled dimensions follow the render scale

#### Scenario: Console text
- **WHEN** a caller echoes text that resembles a command
- **THEN** the console emits text without executing it

#### Scenario: Temporary pet
- **WHEN** the clock passes a configured pet deadline
- **THEN** remaining time stays at zero until dismissal clears the timer

### Requirement: Argument and client context preservation

Level 9 SHALL preserve argument positions, frame source context and current client settings in supported queries.

#### Scenario: Argument transformation
- **WHEN** a callback maps arguments with nil holes
- **THEN** each argument produces one return slot and a secret remains inaccessible to addon code

#### Scenario: Copied table graph
- **WHEN** Forever copies a table with repeated references and a cycle
- **THEN** the copy contains the same reference relationships without sharing the original tables

#### Scenario: Frame factory
- **WHEN** the caller excludes a helper file from source locations
- **THEN** direct and widget source queries identify its caller

#### Scenario: Active locale and level caps
- **WHEN** the active locale and level caps are configured independently of pending settings
- **THEN** queries use the active locale and configured caps

#### Scenario: Friendly history
- **WHEN** the player selects an enemy after a friendly unit and requests the last friend
- **THEN** the last friendly unit becomes the target

### Requirement: Fixture-driven instance, loot and quest state

The level 9 client SHALL use shared fixture state for supported quest, instance and loot calls and preserve loaded confirmation handlers.

#### Scenario: Reset eligible instances

- **WHEN** an eligible leader confirms a reset
- **THEN** only explicitly resettable ordinary dungeon saves are removed
- **AND** the low-level raid preference remains independent

#### Scenario: Query loot

- **WHEN** a unit has loot that the player cannot take
- **THEN** the two eligibility results distinguish presence from access

#### Scenario: Inspect a Forever encounter

- **WHEN** the caller reads encounter drops
- **THEN** passed drops follow other drops and caller mutations leave the fixture intact

#### Scenario: Refresh Forever quests

- **WHEN** the caller refreshes icons or uses an available quest item with a configured duration
- **THEN** the corresponding map cache is invalidated or the shared item cooldown starts

### Requirement: Shared interaction state on both clients

The level 9 client SHALL connect equipment confirmations, threat, social queries, flight map display and faction reads to fixture state.

#### Scenario: Confirm a named bag equip

- **WHEN** a pending bind-on-equip item has been replaced before acceptance
- **THEN** acceptance leaves the replacement untouched

#### Scenario: Distinguish threat targets

- **WHEN** different unit tokens resolve to the same mob GUID
- **THEN** each reads the same configured lead status

#### Scenario: Deliver a friends-of-friends response

- **WHEN** a configured account request reaches its timer callback
- **THEN** the client supplies the filtered list and emits the success event without a payload

#### Scenario: Display a flight map

- **WHEN** the active taxi map has a configured texture
- **THEN** the supplied texture region receives that file ID
- **AND** closing the map preserves benchmark mode

#### Scenario: Read player race faction

- **WHEN** the requested race matches the player's configured race and faction
- **THEN** the result contains the faction name and group tag

### Requirement: Settings notifications and scripted effect snapshots

The level 9 client SHALL notify settings listeners synchronously and provide independent scripted effect snapshots to the stock UI.

#### Scenario: Notify settings listeners

- **WHEN** registration completes or a panel is requested
- **THEN** listeners run before the call returns with zero arguments for completion or two nullable arguments for the panel

#### Scenario: Resolve animation callbacks

- **WHEN** Blizzard Lua replaces numeric trajectory IDs with callbacks
- **THEN** subsequent reads retain the configured numeric IDs

#### Scenario: Change the effect list

- **WHEN** a fixture replaces or clears the effect list
- **THEN** only Forever emits SCRIPTED_ANIMATIONS_UPDATE

### Requirement: Forever locale and interaction queries

The level 9 Forever harness SHALL answer supported locale operations and custom aura and click queries from the selected state.

#### Scenario: Independent locale contexts

- **WHEN** a test changes a context locale
- **THEN** number and plural operations in that context use its rules without changing the active locale

#### Scenario: Parse a localized value

- **WHEN** a numeric string has invalid grouping or trailing input
- **THEN** the parser does not accept a partial value

#### Scenario: Read custom aura options

- **WHEN** a caller supplies ordinary application, dispel, duration bar or caster options
- **THEN** the result retains supported selections and applies documented defaults

#### Scenario: Resolve click interactions

- **WHEN** a binding maps a modified button to targeting or the context menu
- **THEN** the interaction query resolves the default button from the current profile

#### Scenario: Use compatibility methods

- **WHEN** the stock compatibility file provides click modifier wrappers and their slots have no provider
- **THEN** the wrappers call the current global functions without replacing unrelated namespace methods

### Requirement: Native palette data and interaction state

The level 9 harness SHALL supply independent captured color records during UI startup and use fixture state for minimap event requests, item overlays and loot interactions.

#### Scenario: Build client colors

- **WHEN** the census pairs a color object with matching text markup
- **THEN** the palette exposes its tag and RGBA values without sharing mutable records across reads

#### Scenario: Request an external event

- **WHEN** a test requests an available event URL
- **THEN** the harness records the request without launching anything
- **AND** Forever reports a result only when explicitly supplied

#### Scenario: Loot the open window

- **WHEN** Forever requests Loot All
- **THEN** each slot follows the same restrictions as a single loot attempt
- **AND** processing stops if the window closes or is replaced

#### Scenario: Check a carried item

- **WHEN** a Forever addon queries an item overlay or spell condition
- **THEN** identifier queries use item metadata and location queries use the live bag slot

### Requirement: Quest tracker and dialog fixture state

The level 9 client SHALL supply supported quest, scenario and conversation queries from current fixtures.

#### Scenario: Track tasks on Forever

- **WHEN** the map changes or a timed task expires
- **THEN** subsequent queries reflect current map membership and exclude expired tasks from the list

#### Scenario: Read quest presentation on Forever

- **WHEN** a quest has widget sets and an offer is selected
- **THEN** the widget lookup uses quest ID and set type and the dialog origin follows the current offer

#### Scenario: Inspect scenario presentation

- **WHEN** a caller modifies returned theme colors or Forever map icons
- **THEN** the next query retains the configured values

#### Scenario: Hide a timed choice on Forever

- **WHEN** the choice UI hides during a pending response or active countdown
- **THEN** the choice remains available and the countdown follows virtual time

#### Scenario: Ignore a conversation on Forever

- **WHEN** the current talking head is ignored
- **THEN** the line and its animation stay hidden after deferral ends until a new line arrives

### Requirement: Source-backed auction and social interactions

The level 9 client SHALL reflect auction and social actions in local state and keep verified empty overrides separate from modeled behavior.

#### Scenario: Sort and page on Era

- **WHEN** a browse query selects a page after sorting
- **THEN** the client sorts filtered results before selecting rows and keeps owner and bidder views independent

#### Scenario: Request a group on Forever

- **WHEN** a test requests to join a known group
- **THEN** the group records the roles and returns its configured result without changing membership

#### Scenario: Reopen a quest on Forever

- **WHEN** the tracker reopens an auto-accepted area offer
- **THEN** the dialog no longer reports an area trigger and acknowledgement closes it without adding a second log entry

#### Scenario: Review an intentional override

- **WHEN** the installed empty body matches its reviewed source declaration and comment
- **THEN** it remains a default and receives no modeled coverage credit

### Requirement: Level 9 character callback arguments
The level 9 simulator SHALL supply the active power token, full aura refresh data on replacement and timer expiry, guild update and gossip close flags, channel stop identity, explicit item placement cursor transition and client-specific roll message fields.

#### Scenario: A channel ends
- **WHEN** a configured channel ends without an interrupter
- **THEN** the stop callback retains the supplied cast identity and a nil interruption argument before any supplied bar ID

#### Scenario: A random roll reaches chat
- **WHEN** a valid local roll generates a system message
- **THEN** Era sends 17 arguments and Forever includes an eighteenth Discord metadata table

### Requirement: Collection and group callback details
The simulator SHALL identify newly collected mounts, abandoned quests, current and previous talent groups and the unit whose player flags changed.

#### Scenario: Replace a collection
- **WHEN** a mount remains collected and another becomes collected
- **THEN** only the newly collected ID generates a mount addition

#### Scenario: Abandon a normal quest
- **WHEN** the player abandons a quest
- **THEN** the removal callback carries the quest ID and Forever adds a false replay flag

### Requirement: Deliver player and cast state changes
Level 9 SHALL deliver player power, absorb, predicted healing and death transitions, explicit vehicle entry, vehicle exit and active cast updates.

#### Scenario: A spell continues
- **WHEN** a patch changes the timing of an active spell with the same explicit cast identity
- **THEN** the client delivers a delay or channel update with the supplied identity and preserves the start time unless overridden

#### Scenario: Anonymous casts
- **WHEN** a test repeats a cast without a supplied identity
- **THEN** the next cast still starts independently

#### Scenario: Vehicle details
- **WHEN** an unmounted player enters a vehicle with complete entry details
- **THEN** the event supplies the player, frame visibility, control seat, indicator ID, vehicle GUID, exit permission and pitch flag

#### Scenario: Stable player state
- **WHEN** a player patch leaves absorbs, predicted heals, death and resource values unchanged
- **THEN** those transitions do not repeat

### Requirement: World and encounter state changes
The level 9 simulator SHALL expose numbered boss units, validate explicit encounter outcomes and deliver world, threat and unit changes after state updates.

#### Scenario: Encounter status
- **WHEN** a matching active encounter ends with explicit success and unit status records
- **THEN** the listener reads an inactive encounter during the end callback

#### Scenario: Roster and threat
- **WHEN** a boss moves slots or its threat changes
- **THEN** roster callbacks follow slot identity and threat callbacks use visible unit tokens

#### Scenario: World state
- **WHEN** a player crosses a known indoor boundary or returns from ghost to living
- **THEN** the corresponding callback has no payload

#### Scenario: Stable target
- **WHEN** a unit retains its GUID and its connection changes
- **THEN** the callback carries its token and current connection flag

### Requirement: Route incoming messages locally
Level 9 SHALL route supported incoming chat and addon messages through existing client state, preserve outgoing capture without loopback and keep accepted lines across reload.

#### Scenario: Prefix subscription
- **WHEN** a packet arrives with a prefix the client has not registered
- **THEN** no addon message callback fires

#### Scenario: Chat visibility
- **WHEN** a display filter suppresses a received line
- **THEN** the original message remains available to raw event handlers and chat line queries

#### Scenario: Group routing
- **WHEN** the group roster identifies a sender as leader
- **THEN** the selected group type and category determine the leader event

#### Scenario: Reload
- **WHEN** a test reuses a packet table for distinct messages and reloads
- **THEN** each accepted line retains its original values without another delivery

### Requirement: Dispatch character transitions
Level 9 SHALL deliver changed stats, party availability, spellbook, form, rest, vendor and flight events through existing state.

#### Scenario: Accepted spell
- **WHEN** a player completes target selection
- **THEN** the sent event shares the cast GUID with the start or success event

#### Scenario: Retained member
- **WHEN** a retained party member disconnects
- **THEN** the disable event identifies the current unit token

### Requirement: Bank, minimap and server message delivery
Level 9 SHALL use shared bank state, main minimap zoom and typed inbound lines for callback delivery.

#### Scenario: Era bank slot
- **WHEN** the next slot has a configured affordable price and the bank is open with capacity
- **THEN** purchase debits the purse once and updates the slot count before notification

#### Scenario: Minimap zoom
- **WHEN** the main minimap zoom changes
- **THEN** its zero-argument event sees the new value

#### Scenario: Account whisper
- **WHEN** a fixture supplies a valid account whisper
- **THEN** its account ID arrives in argument 13 and line history retains its text

### Requirement: Drive input and state callbacks
Level 9 SHALL expose changed state to global mouse, control effect, overlay, restriction, summon, skill, loot and marker handlers.

#### Scenario: Mouse handler fails
- **WHEN** a simulated mouse down handler throws
- **THEN** the temporary held button is cleared

#### Scenario: Control effect reindex
- **WHEN** a preceding effect disappears
- **THEN** the surviving effect does not trigger an addition

#### Scenario: Skill abandonment
- **WHEN** a player abandons an eligible skill using the client identifier
- **THEN** the skill and matching profession update before notification

### Requirement: Drive spellbook and panel edges
Level 9 SHALL share Era pet autocast state across legacy slot and name calls, check Forever level link by spell ID and notify repeat and panel transitions.

#### Scenario: Repeated opening
- **WHEN** two consecutive trainer snapshots are open
- **THEN** the second emits no additional show event

#### Scenario: Active spell
- **WHEN** an automatic repeat spell enters and leaves the active spell set
- **THEN** listeners receive one start and one stop

### Requirement: Serve Era panel calls from shared state
Era SHALL resolve legacy spellbook queries, visible faction and crafting rows and auction operations using their existing data providers.

#### Scenario: Auction cancellation
- **WHEN** the player cancels an eligible visible owner row
- **THEN** the simulation deducts the cancellation cost once and schedules an owner refresh

#### Scenario: Hidden selection
- **WHEN** a crafting header hides a selected recipe and expands again
- **THEN** the same recipe is selected

### Requirement: Session and local action state
Level 9 SHALL expose game context before login, distinguish UI reload at file scope, reopen valid seeded NPC dialogs and track local item and vocal playback.

#### Scenario: Reload during an addon test
- **WHEN** an addon reloads its UI
- **THEN** its files see game context and first load is false

#### Scenario: Reopen a closed interaction
- **WHEN** the addon interacts with the seeded valid NPC after closing its frame
- **THEN** the frame show callback observes the reopened state

#### Scenario: Vocal playback disabled
- **WHEN** error speech is disabled and an addon requests a vocal error sound
- **THEN** the harness creates no playback record

### Requirement: Channel and logged message routing
Level 9 SHALL deliver channel membership and notice lines only for active channels and route logged addon messages by prefix.

#### Scenario: Logged message with registered prefix
- **WHEN** a fixture supplies a logged message for a subscribed prefix
- **THEN** the addon receives only the logged variant with nine arguments

### Requirement: Dialog and document fixtures
Level 9 SHALL expose the active tabard quote and save state, widget prompt actions and the open book layout.

#### Scenario: Save a tabard
- **WHEN** a model saves an eligible tabard
- **THEN** the pending event fires and another save is unavailable

#### Scenario: Acknowledge a display
- **WHEN** a widget prompt receives acknowledgement
- **THEN** the prompt stays active until closed

#### Scenario: Turn a full page
- **WHEN** the player turns a page in a full-page book
- **THEN** the layout flag remains true until the book closes

### Requirement: Account and group callbacks
The harness SHALL track connected account transitions by ID and report party countdown initiators by GUID.

#### Scenario: Reorder accounts
- **WHEN** an updated friend list changes only the order
- **THEN** no online or offline notifications fire

#### Scenario: Receive an invitation
- **WHEN** a new request appears after initialization
- **THEN** its callback identifies the inviting account

#### Scenario: Start a group countdown
- **WHEN** a grouped player starts a countdown
- **THEN** the listener receives the GUID, remaining time, total time, chat flag and player name

### Requirement: Unit and action transitions
Level 9 SHALL publish movement, model, phase, power bar, vehicle, action bar, spell charge and timer changes from fixture state.

#### Scenario: Repeat a movement and timer snapshot
- **WHEN** identical moving and breath timer state is supplied twice
- **THEN** only the first snapshot starts movement and the timer

#### Scenario: Quiet cast failure
- **WHEN** a current cast ends with failed_quiet
- **THEN** the unit receives the quiet failure callback and stop with the original IDs

#### Scenario: Era death history
- **WHEN** the player dies with unrestricted Era combat log access
- **THEN** the common death entry is readable during the unfiltered callback and matching enabled filters receive it

### Requirement: Item, notification and PvP fixtures
Level 9 SHALL use active item locations, merchant rows, player class and PvP state to answer related queries and emit native feedback events.

#### Scenario: Check preferred armor
- **WHEN** the player class changes while a bag item stays in place
- **THEN** the preference query uses the new class

#### Scenario: Notify money loot
- **WHEN** a loot money notification arrives
- **THEN** the player receives a formatted message without a balance change

#### Scenario: Report an inactive teammate
- **WHEN** a battleground player reports a roster member
- **THEN** the simulation records the requested GUID without deciding the result

### Requirement: Character service transitions
Level 9 SHALL preserve identities across inspections, group changes and pet updates and distinguish instance travel from login.

#### Scenario: A target changes before inspection completes
- **WHEN** the pending unit resolves to another GUID on the next tick
- **THEN** no readiness event fires for the stale request

#### Scenario: Travel within a session
- **WHEN** a loading instance is replaced by the destination
- **THEN** the addon observes world entry with both login and reload flags false

#### Scenario: Repeated pet snapshot
- **WHEN** a pet with the same GUID keeps the same happiness and experience
- **THEN** the harness emits no new happiness or experience update

### Requirement: Guild actions and Era frame queries
The harness SHALL use the active guild roster and Era unit fixtures to answer guild and unit frame calls.

#### Scenario: Confirm guild master replacement
- **WHEN** an eligible officer confirms the popup with a ranked guild roster
- **THEN** the player becomes guild master and a second request has no effect

#### Scenario: Override exact health knowledge
- **WHEN** an Era unit has an explicit health knowledge flag
- **THEN** the predicate returns the supplied flag

### Requirement: Queue and targeting identity
Level 9 SHALL distinguish a queued player spell from a running one and keep the same targeting GUID through placement.

#### Scenario: Cancel a queued spell
- **WHEN** the addon cancels a queued ID during a cast
- **THEN** only the running spell remains current

#### Scenario: Place a targeting spell
- **WHEN** the fixture places an active ground target
- **THEN** the reticle clears and the sent event identifies the same cast

### Requirement: Item confirmation and client actions
The harness SHALL resolve refundable mail confirmations against the held item and provide supported unit and action answers from local state.

#### Scenario: Remove an item during confirmation
- **WHEN** the cursor no longer holds the pending item
- **THEN** acceptance leaves the mail slot empty and preserves refund eligibility

#### Scenario: Release a Forever action
- **WHEN** the addon releases a populated action slot
- **THEN** the action history includes the resolved slot and supplied unit and button

#### Scenario: Cancel Era tracking
- **WHEN** a tracking buff is cleared
- **THEN** the tracking texture and spell clear and listeners receive the update

### Requirement: Isolated client feedback
Level 9 SHALL use local state for clipboard text, system messages, keyring occupancy and supported cursor queries.

#### Scenario: Copy an item link
- **WHEN** an addon copies an item link with markup removal enabled
- **THEN** the character snapshot contains the displayed text and the call returns its byte count without writing to the host clipboard

#### Scenario: Notify a system message listener
- **WHEN** an addon sends a system message
- **THEN** its listener receives the text in the client-specific system chat payload

### Requirement: Gamepad and loot state
The harness SHALL share input settings, temporary overrides and loot records with their level 9 queries.

#### Scenario: Release a temporary setting
- **WHEN** a Forever addon removes a temporary CVar
- **THEN** the underlying saved value is visible and unrelated overrides remain

#### Scenario: Read loot after taking an item
- **WHEN** a slot is looted
- **THEN** subsequent loot snapshots preserve the indices of remaining slots

#### Scenario: Request automatic loot
- **WHEN** a Forever addon requests the automatic loot toggle
- **THEN** the next loot window reports that preference and consumes it

### Requirement: Retain model pose and child bounds
Level 9 SHALL keep frozen animation and kit state per model and size supported frames from child bounds.

#### Scenario: Change animation playback
- **WHEN** playback replaces a frozen pose and a kit is stopped
- **THEN** the new animation remains and other models keep their kits

#### Scenario: Resize a Forever frame
- **WHEN** a frame resizes to the bounds of its visible children
- **THEN** the new size uses local frame units and respects protected frame restrictions

### Requirement: Client-specific honor and context
Level 9 SHALL expose inspect honor records separately from personal honor and answer achievement readiness, zone and local time from fixtures.

#### Scenario: Inspect another character
- **WHEN** an addon reads an inspect record
- **THEN** Era returns twelve fields and Forever returns nine including the next honor threshold

#### Scenario: Advance local time
- **WHEN** the simulated clock advances one minute
- **THEN** the local time query follows the simulated date

### Requirement: Quest metadata and player state queries
Level 9 SHALL read watch, quest metadata, movement and player availability queries from the corresponding fixture records.

#### Scenario: Distinguish quest references
- **WHEN** the log contains collapsed headers
- **THEN** Era hard watches follow visible positions and Forever story queries use quest IDs

#### Scenario: Check independent login state
- **WHEN** a login fixture has a temporary network disconnect
- **THEN** the login query remains independent of the connection query

### Requirement: Trainer and auction fixture queries
Level 9 SHALL resolve trainer links and rank values on both clients and Era auction subclasses and deposits from fixture records.

#### Scenario: Read trainer data
- **WHEN** a visible service has an item link and the trainer has rank values
- **THEN** the service query returns that link and the rank query returns rank, maximum and modifier in order

#### Scenario: Quote a stack on Era
- **WHEN** the seller requests multiple stacks for a priced duration and queries the item class
- **THEN** the quote uses the total requested quantity and the subclass query returns separate ordered IDs

### Requirement: Completed tutorial navigation
Level 9 SHALL return the closest flagged tutorial ID in the requested direction.

#### Scenario: Navigate sparse history
- **WHEN** the test flags tutorials 2, 5 and 10 and requests the next completed tutorial from 5
- **THEN** the result is 10

#### Scenario: Detect a boost scenario
- **WHEN** the pinned Forever bootstrap reads a scenario of the boost tutorial type
- **THEN** its scenario check returns true

### Requirement: Verified settings and social helpers
Level 9 SHALL reuse pinned settings and Battle.net helpers when the source and generated slots match.

#### Scenario: Reuse the graphics initializer
- **WHEN** an addon requests a quality section with two settings
- **THEN** the source initializer retains the settings and computes their extent without repeating registration

#### Scenario: Resolve a game identity
- **WHEN** an Era friend has multiple games and one matches the given GUID
- **THEN** the legacy query returns the matching game and parent account IDs

#### Scenario: Record a role request
- **WHEN** a connected Forever player confirms an invite request to an online game account
- **THEN** the local request retains the game ID and three role choices

### Requirement: Forever combat samples
Level 9 SHALL resolve ranged power, spell critical chance and glancing values from exact samples and honor unit stat restrictions.

#### Scenario: Default weapon skill
- **WHEN** a glancing query omits weapon skill
- **THEN** the lookup uses the configured main hand skill with the supplied defense skill

### Requirement: Locale query subsets
Level 9 SHALL support common Latin auction text on both clients and use the selected Forever locale for supported formatting.

#### Scenario: Return native string positions
- **WHEN** a Forever test requests character boundaries in supported decomposed Latin text
- **THEN** the offsets use one-based byte positions and keep the accent with its letter

#### Scenario: Format a short UTC date
- **WHEN** the French context formats the Unix epoch as a short UTC date
- **THEN** the day precedes the month and the year uses four digits

### Requirement: Widget callbacks and model state
Level 9 SHALL dispatch stored function attributes and use existing camera and unit state for model queries.

#### Scenario: Refresh a unit
- **WHEN** the selected unit's outfit changes and the model refreshes
- **THEN** the model refreshes its appearance using the stored unit selection

#### Scenario: Project a visible point
- **WHEN** a scene projects a point along the camera axis inside the clip range
- **THEN** the result includes viewport coordinates and depth

#### Scenario: Request another player choice
- **WHEN** a Forever choice has a positive reroll allowance and the addon requests another choice
- **THEN** the request is visible and the current choice remains until the next fixture update

### Requirement: Match, pet and sound fixture results
Level 9 SHALL read duel, pet and score details from their existing records and sound kit counts from fixtures.

#### Scenario: Cancel a duel on Era
- **WHEN** a challenger withdraws or the pending duel is cancelled
- **THEN** the old challenger identity is no longer returned

#### Scenario: Sort a Forever scoreboard
- **WHEN** a score column is selected while a faction filter is active
- **THEN** the filtered view uses the same ordering as the full scoreboard

#### Scenario: Confirm an Era pet reset
- **WHEN** a pending reset is affordable and the trainer is in range
- **THEN** the fee is charged once and pet commands remain

### Requirement: Social and profiling fixture queries
Level 9 SHALL resolve rank permissions and CPU samples from fixture state and deliver Era honor requests only for a current inspection.

#### Scenario: Cancel an inspection
- **WHEN** an Era inspection is cleared before its honor callback runs
- **THEN** the pending result is discarded

#### Scenario: Reset sampled CPU totals
- **WHEN** a test resets CPU usage
- **THEN** event and frame samples both return zero time and calls

### Requirement: Soft targets and interaction state
Level 9 SHALL expose soft unit records and simulate interaction changes using existing character state.

#### Scenario: Soft interaction changes
- **WHEN** the interaction GUID changes
- **THEN** listeners receive previous and current identities subject to Forever identity restrictions

#### Scenario: Pinned Era mastery
- **WHEN** the Era compatibility source is available
- **THEN** its legacy mastery query reads the existing specialization provider

#### Scenario: Forever trade target
- **WHEN** the trade target hover changes
- **THEN** the hover state changes independently of the held cursor

### Requirement: Stateful loot, prompt and playback fixtures
Level 9 SHALL retain server batch identity independently of local choices and derive notifications from explicit fixture transitions.

#### Scenario: End a roll batch
- **WHEN** a local choice removes a roll and the next server snapshot omits the batch
- **THEN** listeners receive completion once with the batch handle at the snapshot

#### Scenario: Finish sound playback
- **WHEN** a fixture finishes an active sound that requested notification
- **THEN** the handle stops playing and listeners receive that handle once

#### Scenario: Report performance warnings
- **WHEN** the UI submits a valid performance message
- **THEN** the harness records a local copy without transmitting it

### Requirement: Offline store requests and auction posting
Level 9 SHALL use available stock store request wrappers and track Era auction posting against a selected bag item.

#### Scenario: Store visibility
- **WHEN** the pinned inbound wrapper shows a store frame and escape closes it
- **THEN** the visibility query follows the private frame without a purchase

#### Scenario: Cancel a partial posting
- **WHEN** an Era addon cancels after one queued stack posts
- **THEN** only the completed stack consumes items and deposit money

#### Scenario: Center the camera
- **WHEN** an addon invokes CenterCamera
- **THEN** simulated yaw and pitch reset while zoom and the view slot remain unchanged

### Requirement: Offline token and quest confirmation state
Level 9 SHALL use available stock token dialogs with private state and maintain pending shared quest offers.

#### Scenario: Quote expiry
- **WHEN** a token sale confirmation exceeds its supplied lock duration
- **THEN** the stock dialog closes and the pending request clears without spending money or delivering a token

#### Scenario: Pending quest withdrawal
- **WHEN** a quest snapshot replaces an unaccepted share with no offer
- **THEN** a later confirmation cannot add the withdrawn quest

#### Scenario: Indexed active quest
- **WHEN** an active quest giver entry omits level and completion
- **THEN** the matching logged quest supplies them

### Requirement: Catalog panels and permanent letter copies
Level 9 SHALL connect available stock shop scripts to their local controls and support copying eligible mail to a readable bag item.

#### Scenario: Shop preview visibility
- **WHEN** the addon opens and closes a store preview
- **THEN** the stock store callbacks record the visibility transitions

#### Scenario: Local catalog selections
- **WHEN** the source-backed catalog receives a top-up or refund request
- **THEN** the panel reflects the request and handles escape without a transaction

#### Scenario: Retry a letter copy
- **WHEN** the bag is full and the player retries after freeing a slot
- **THEN** only the successful claim marks the message copied and creates one readable letter

### Requirement: Offline inventory requests and panel transitions
Level 9 SHALL expose simulated world drops, explicit combat hits and available stock panel logic.

#### Scenario: Drop a split stack
- **WHEN** an offline left click on WorldFrame requests deletion of a split stack
- **THEN** confirmation can remove only the held portion and cancellation preserves the item

#### Scenario: Change scene
- **WHEN** a Forever fixture replaces a default scene with a minigame
- **THEN** the old scene closes before the new open notification and the stock manager activates its mode

#### Scenario: Observe achievements
- **WHEN** an achievement is earned under an available child category with the Forever tracker loaded
- **THEN** the parent reports the unviewed challenge until the child category is viewed

### Requirement: Unit feedback and explicit action failures
Level 9 SHALL signal combo target, temporary health, encounter and chat layout changes and support explicit screenshot and Forever talent commit failures.

#### Scenario: Combo points follow the selected GUID
- **WHEN** a fixture moves combo points to a different GUID
- **THEN** the addon receives a combo target change and reads zero points on the former target

#### Scenario: A staged commit fails
- **WHEN** an editable Forever config with staged changes requests a failed commit
- **THEN** the addon receives the config ID and can roll back the draft

### Requirement: Stock queue and collection helpers
The level 9 loader SHALL resolve stock queue pools, checkbox labels, Era tooltip and time helpers and Forever collection and weekly reward bootstraps when their source is present.

#### Scenario: Switch collection pages
- **WHEN** the Forever collection addon loads successfully and a toy shortcut selects an item
- **THEN** the supplied toy journal receives the item ID and the collections panel selects the toy tab

### Requirement: Connection and loot queries
The character provider SHALL keep home and world protocols independent of IP versions and expose fixture-backed loot specialization, bank reagent, GUID confirmation and world loot queries on supported clients.

#### Scenario: World loot identity
- **WHEN** a target provides world loot information and a GUID
- **THEN** unit and GUID lookups return equivalent details without exposing the fixture to mutation

### Requirement: Replay explicit edit mode layout pairs
The level 9 harness SHALL import independent copies of supplied layouts and flag unknown imports or unmatched exports as missing evidence.

#### Scenario: Layout settings change after import
- **WHEN** an addon changes a nested setting without supplying a corresponding export string
- **THEN** export returns an empty string and another import returns the original settings

### Requirement: Display, input and store fixture actions
The harness SHALL use the active fixture for display commits, supported binding commands, build options, store availability, Era product selection and Forever account preferences.

#### Scenario: Restart graphics before committing the window
- **WHEN** a settings commit requests both operations
- **THEN** the graphics restart listener sees the restart before the window snapshot changes

#### Scenario: Select an unavailable product
- **WHEN** an Era choice lists a disabled product
- **THEN** requesting that product leaves the choice pending

### Requirement: World and communication fixture transitions
Level 9 SHALL report changed group phases, pet actions, cast identifiers, voice and invitation state. Forever SHALL use supplied phase options and explicit shard transfer outcomes and load the available stock panel bootstraps.

#### Scenario: A transfer deadline passes
- **WHEN** the deadline expires before the fixture reports an outcome
- **THEN** the remaining time is zero and the transfer stays pending

#### Scenario: An invite remains unchanged
- **WHEN** a new snapshot contains the same channel and inviter with different capitalization
- **THEN** the listener receives no duplicate invitation

### Requirement: Restricted infrastructure shares the fixture registry

Level 9 SHALL use one registry for handles and snippets when the pinned restricted infrastructure is complete.

#### Scenario: Incomplete module

- **WHEN** the source omits a required restricted table primitive
- **THEN** the fallback handle registry remains usable

### Requirement: Revision-specific account and activity fixtures

Level 9 SHALL use the selected client payload for connection and quest removal changes and expose configured help replies.

#### Scenario: Ticket absence

- **WHEN** a hook requests a web ticket with an explicit false ticket fixture
- **THEN** the next frame delivers a negative ticket reply with eight arguments

#### Scenario: Replay quest removal

- **WHEN** a replay quest leaves the quest snapshot
- **THEN** both clients deliver the quest ID and Forever adds the replay flag

### Requirement: Pending prompts and item selections

Level 9 SHALL tie a live prompt to its source snapshot and a pending bind conversion to the selected item.

#### Scenario: The original prompt expires after a replacement

- **WHEN** a replacement snapshot supersedes a prompt before its timer fires
- **THEN** the obsolete timer cannot deliver a timeout for the replacement

#### Scenario: A bag slot changes

- **WHEN** another item replaces the pending item before the player accepts
- **THEN** the replacement remains unchanged

### Requirement: Research and group selection state

The harness SHALL keep research branch IDs distinct from list indices and respect finder access when processing backfill.

#### Scenario: A party matches but the finder is disabled

- **WHEN** the party ID matches an offer on a client with the dungeon finder disabled
- **THEN** the offer is unavailable and cannot start backfill

### Requirement: Event identity follows dispatch scope

Level 9 SHALL resolve the current event ID from the caller's explicit event map and keep profile samples separate.

#### Scenario: A callback triggers another event

- **WHEN** the nested callback returns
- **THEN** the outer callback reads its original event ID

### Requirement: Client metadata remains isolated

Level 9 SHALL return independent console collection and script records without executing their contents.

#### Scenario: A consumer edits an element

- **WHEN** a consumer changes a nested collection reference in the result
- **THEN** the next lookup still has the configured reference

### Requirement: Legacy companion state follows the linked journal

Level 9 SHALL use the journal's eligibility and selection state for explicitly linked companion rows.

#### Scenario: Unusable mount

- **WHEN** an addon calls a legacy index linked to an unusable mount
- **THEN** the journal remains unchanged and no companion update is sent

#### Scenario: Dismiss a linked pet

- **WHEN** the addon dismisses a summoned critter by type
- **THEN** its update handler sees the legacy row inactive and the pet journal selection cleared

### Requirement: Client service fixtures preserve existing inputs

Level 9 SHALL support a numeric season with separate reward data and the legacy reward table on Forever.

#### Scenario: Numeric season

- **WHEN** a hook supplies a numeric season and separate rewards
- **THEN** the season query returns that number and the reward queries read the separate record

### Requirement: Character data and input language fixtures
Level 9 SHALL use supplied profession, tabard, visibility and input data and retain stock Mac registration gates. Forever SHALL support quest item ranges, contribution costs, upgrade queries and master roll cancellation.

#### Scenario: Cancel a roll
- **WHEN** a test cancels an active master roll by loot slot
- **THEN** the roll ends and the item stays in the slot

#### Scenario: Toggle one edit box
- **WHEN** a test configures an alternate input language and toggles one box
- **THEN** that box reports the new language before its callback and other boxes keep their language

### Requirement: Camera geometry and client-specific fixtures
Level 9 SHALL read supplied camera poses and transforms, reuse scoped pool and map exports, and honor client availability for frame options, contribution, inventory and talent queries.

#### Scenario: Missing model data
- **WHEN** an addon refreshes a model without a matching camera pose
- **THEN** the harness records a typed default and retains the existing position

#### Scenario: Selected model geometry
- **WHEN** a test supplies a camera-to-model matrix
- **THEN** the transformed point includes translation and supports vector access

#### Scenario: Frame options
- **WHEN** a Forever addon requests a forbidden frame through options
- **THEN** frame creation fails before the name is registered

### Requirement: Level 9 login and world updates
Level 9 SHALL deliver binding readiness per UI load and render readiness after the first positive frame unless explicitly delivered. It SHALL derive timer, pet, trainer and world notifications from the applicable client state.

#### Scenario: First frame
- **WHEN** a hook drains zero-delay timers and then advances two frames
- **THEN** the addon receives one render notification after the first frame's update

#### Scenario: Pet replacement
- **WHEN** the player changes pets before a delayed dismissal completes
- **THEN** the replacement pet remains active

#### Scenario: Timer removal
- **WHEN** a world timer disappears from the supplied state
- **THEN** the stop listener receives its ID and can no longer query the old timer

### Requirement: Cache and character update notifications
Level 9 SHALL deliver tooltip completion, portrait, faction, battlefield, spell and group notifications from client state. Forever SHALL also deliver cursor, source collection and trait tree changes.

#### Scenario: Duplicate tooltip request
- **WHEN** an addon queries the same uncached item through a tooltip twice before delivery
- **THEN** one tooltip data update arrives when the item is readable

#### Scenario: Changed collection source
- **WHEN** a Forever transmog source becomes collected in the next source snapshot
- **THEN** the addon receives the changed source ID

#### Scenario: Incoming loot
- **WHEN** a Forever fixture supplies an encounter loot notice
- **THEN** the addon receives the notice without a synthetic change to inventory

### Requirement: Panel ownership and translation readiness
Level 9 SHALL match close requests to the active interaction and scope translation readiness to the current text.

#### Scenario: Unrelated panel closes
- **WHEN** a close request targets a different NPC interaction
- **THEN** the current interaction stays active

#### Scenario: Translation expires after replacement
- **WHEN** a previous text finishes translation after a new text replaces it
- **THEN** the stale timer cannot mark the new text ready

### Requirement: Explicit campaign and collection replies
Level 9 SHALL isolate returned campaign and collection rows from stored data and distinguish unavailable campaign replies from empty lists.

#### Scenario: Empty campaign
- **WHEN** Forever requests lore for a campaign with an explicit empty list
- **THEN** the listener receives the campaign ID and an empty list

#### Scenario: Missing lore
- **WHEN** a campaign lacks lore data
- **THEN** the request sends no reply

#### Scenario: Pending activities cleared
- **WHEN** an addon clears pending activity IDs
- **THEN** the next pending list is empty and tracked activities retain their progress

### Requirement: Client service fixture isolation
Level 9 SHALL keep export requests in memory and scope supplied sort keys to their locale and collation strength.

#### Scenario: Busy export
- **WHEN** a second save request arrives during an active export
- **THEN** the query reports that an export is already in progress and preserves the original request

#### Scenario: Completion received twice
- **WHEN** two identical completed snapshots follow a single export request
- **THEN** the listening addon receives one result without any file writes

#### Scenario: Locale context changes
- **WHEN** a Forever locale context changes its locale
- **THEN** subsequent sort key queries use the new locale and requested strength

### Requirement: Simulated battle and challenge snapshots
Level 9 SHALL distinguish repeated snapshots from new pet battle phases and match Forever challenge results to the active run.

#### Scenario: Same pet round
- **WHEN** the fixture repeats the same active pet and playback round
- **THEN** the listener receives no new opening, pet change or playback event

#### Scenario: Unrelated challenge result
- **WHEN** the completion map or supplied level differs from the prior active run
- **THEN** the listener receives no challenge completion

### Requirement: Separate Era roster and display selections
Level 9 SHALL scope Era roster selections to the selected team and keep craft and quest display operations independent of catalog order.

#### Scenario: A quest watch moves
- **WHEN** an Era addon shifts a watched quest
- **THEN** the watch order changes and the quest log retains its row order

### Requirement: Use per-client callback metadata
Level 9 SHALL read callback flags from the selected event manifest and accept earlier manifests without flags.

#### Scenario: Original event manifest
- **WHEN** an event exists but has no callback flag
- **THEN** its validity remains true and its callback query returns false

### Requirement: Load companion and toast providers from local source
Level 9 SHALL use applicable Forever stock companion configuration and covenant choice toast methods when pinned sources are present.

#### Scenario: A companion level changes
- **WHEN** a test refreshes the companion level mixin with a configured label and level
- **THEN** the stock method sets the label to that level

### Requirement: Separate progression entry points from panel availability
Level 9 SHALL load applicable Forever progression bootstrap scripts independently of the panel implementation.

#### Scenario: A progression panel cannot load
- **WHEN** an entry point requests an unavailable panel
- **THEN** no call reaches the missing panel and the fixture does not activate the service

### Requirement: Client service snapshots and requests
Level 9 SHALL keep achievement, cursor, inventory, browse, area, account, archaeology and covenant fixtures scoped to their client surface.

#### Scenario: History becomes available
- **WHEN** Forever first receives artifact history with existing completions
- **THEN** it emits no completion until a subsequent loaded snapshot shows a new completion for the selected artifact

#### Scenario: Sanctum snapshot changes
- **WHEN** a fixture replaces the sanctum before a queued catch-up reply
- **THEN** the obsolete reply is suppressed

### Requirement: Opaque URL and macro calls
Level 9 SHALL record URL and macro requests without launching destinations or executing text.

#### Scenario: Session changes
- **WHEN** a test resets its character or reloads after making requests
- **THEN** both request traces are empty

### Requirement: Client service response boundaries
Level 9 SHALL use explicit position rows on both clients, Era roster requests and Forever garden, forge, season and scrapping state.

#### Scenario: Pending scrap changes
- **WHEN** a Forever test removes pending items in bulk
- **THEN** the observer sees a single pending change after the removal and the items remain in inventory

### Requirement: Inert script requests and typed client replies
Level 9 SHALL record script and supported click binding requests without execution and deliver validated diagnostic, movement, minimap and service updates.

#### Scenario: A warning repeats
- **WHEN** two identical client warnings arrive
- **THEN** a registered listener receives both texts in order

#### Scenario: A service description arrives
- **WHEN** an open trainer refreshes the description of the selected spell
- **THEN** the selection follows that spell and the trainer description callback fires

#### Scenario: Talent failure inspection
- **WHEN** a Forever test clears supplied failure IDs
- **THEN** the list is empty and the configured talent lock remains unchanged

### Requirement: Local service requests and account replies
Level 9 SHALL expose explicit client device, social and character fixtures and keep survey and party pose requests local.

#### Scenario: Location visibility changes
- **WHEN** the Forever account changes its recent allies location permission
- **THEN** the listener reads the committed setting during a zero-argument callback and repeated writes stay silent

#### Scenario: Ineligible party pose
- **WHEN** an extra action is requested for an unknown pose
- **THEN** the previous eligible request stays unchanged

### Requirement: Local interaction requests and character notifications
Level 9 SHALL expose vehicle aim, eligible charter offers and Forever world loot requests without performing input or granting outcomes.

#### Scenario: Spell display button forwarding
- **WHEN** the pinned Forever spell display receives either mouse button for a world loot object
- **THEN** the trace preserves the attached unit and left button flag and the object remains available

#### Scenario: Quest criteria update
- **WHEN** a quest fixture supplies a criteria update
- **THEN** the listener receives the quest and tree IDs, description and counts once

### Requirement: Guild calendar and client context fixtures
Level 9 SHALL support read-only running macro context, kiosk availability and guild calendar notifications on both clients.

#### Scenario: Personal calendar edit
- **WHEN** a replacement calendar changes a personal event without affecting any guild entry or position
- **THEN** the guild news listener receives no change notification

#### Scenario: Guild event removal
- **WHEN** a replacement calendar removes the last guild event
- **THEN** the listener reads zero guild events during the callback

### Requirement: Test setting reset and lobby snapshots
Level 9 SHALL isolate explicitly marked test settings and keep Forever lobby status independent of queue access.

#### Scenario: Reset a changed test setting
- **WHEN** a hook marks one of two changed settings and calls ResetTestCVars
- **THEN** only the marked setting returns to its registered default

#### Scenario: Display queue state
- **WHEN** a hook supplies a Forever lobby snapshot
- **THEN** status reads reflect it without enabling matchmaking

### Requirement: Explicit premade listing expiration
Level 9 SHALL deliver the supplied expiration cause only when an active listing disappears.

#### Scenario: A listing times out
- **WHEN** a fixture replaces a listing with a timeout
- **THEN** listeners receive the timeout event once and see no active listing

### Requirement: Client request traces and optional service snapshots
Level 9 SHALL keep local requests separate from service outcomes and read explicit Forever party and script budget data.

#### Scenario: Inspect a login party
- **WHEN** a hook supplies party invites on Forever
- **THEN** invite index zero returns the first name and inviter GUID without changing matchmaking availability

#### Scenario: Reset CPU counters
- **WHEN** a hook supplies script budget limits and resets CPU usage
- **THEN** the supplied budget limits remain intact

#### Scenario: Request authorization
- **WHEN** an enabled unauthorized account requests Discord authorization
- **THEN** the request is observable and the account stays unauthorized

### Requirement: Pinned pet tooltip parser exports
The Forever loader SHALL expose both private-block parser declarations with their original shared state.

#### Scenario: Parse a pet ability expression
- **WHEN** an addon supplies an ability with an attack stat to the stock parser
- **THEN** the rendered description uses that stat

### Requirement: Offline feedback results and matchmaking traces
Level 9 SHALL isolate feedback results from report content and keep matchmaking requests separate from supplied party and queue snapshots.

#### Scenario: Submit a local report
- **WHEN** a hook supplies a successful bug result and submits a report
- **THEN** the hook receives true and the trace stores notification preference without report text

#### Scenario: Respond to a proposed queue
- **WHEN** a Forever hook declines a pending lobby offer
- **THEN** the request records the choice and the queue snapshot remains unchanged

### Requirement: Legacy survey and War Game fixture reads
Level 9 SHALL distinguish unknown lists from explicitly supplied survey labels and War Game rows.

#### Scenario: Read an empty menu
- **WHEN** a hook supplies an empty War Game list and selection zero
- **THEN** both the count and selection return zero

### Requirement: Item-scoped Runeforge queries and request isolation
Level 9 SHALL distinguish Runeforge items by location, preserve modifier order and keep item requests separate from inventory mutations.

#### Scenario: Equal item IDs in different slots
- **WHEN** only one slot has a matching power list
- **THEN** only that slot returns the supplied powers

### Requirement: Visible War Game rows and session snapshots
Level 9 SHALL use visible indices for War Game queries and require explicit kiosk opt-in for session state.

#### Scenario: Collapse an earlier section
- **WHEN** a section above the selected map collapses
- **THEN** the visible selection index changes and still identifies the same map

#### Scenario: Kiosk disabled
- **WHEN** a session is present without the account opt-in
- **THEN** the session cannot enable kiosk behavior

### Requirement: Multicast choice updates and detached notification records
Level 9 SHALL publish changed multicast choices before notifying listeners and return independent level toast records.

#### Scenario: Replace multiple slots
- **WHEN** a single character snapshot changes several multicast slots
- **THEN** the listener sees all new choices in one callback

#### Scenario: Edit a level toast
- **WHEN** an addon modifies a returned toast
- **THEN** subsequent queries and the pending notification queue remain unchanged

### Requirement: Pinned class identity and tutorial ownership
Level 9 SHALL use one class registry per simulated client when the pinned library is available and retain its packaged fallback otherwise.

#### Scenario: An addon derives from a tutorial
- **WHEN** a Forever addon constructs a subclass of the tutorial base
- **THEN** instance checks recognize both the base and the active Object class

### Requirement: Independent PvP failure records
Forever SHALL keep PvP talent failure IDs separate from ordinary talent failures.

#### Scenario: Clear PvP failures
- **WHEN** a hook clears its PvP failure list
- **THEN** ordinary talent failures remain available

### Requirement: Bounded client exception metadata
Level 9 SHALL keep at most 50 frame counts in the opt-in exception trace and exclude diagnostic text.

#### Scenario: A map pin reports an error
- **WHEN** the Forever pin reports an invalid map with tracing active
- **THEN** the trace records one skipped frame without retaining the message

### Requirement: Isolated support requests and debug pin reads
Both clients SHALL keep ticket request traces separate from service state and restrict debug pin snapshots to the supplied GM role.

#### Scenario: A ticket deletion is requested
- **WHEN** a test invokes the legacy ticket deletion call
- **THEN** the trace records its name and the supplied ticket remains unchanged

#### Scenario: An ordinary player reads debug pins
- **WHEN** the fixture contains debug objects without a GM client role
- **THEN** no debug object data is returned

### Requirement: Stable addon scopes and client-specific service reads
Level 9 SHALL preserve the original addon environment independently of stock exports and resolve service fixtures on their supported clients.

#### Scenario: Addon replaces its global table variable
- **WHEN** an addon assigns another table to _G
- **THEN** both environment queries still return the original addon environment and ordinary stock callbacks retain their export scope

#### Scenario: Era selection changes
- **WHEN** a selected reforge item is replaced
- **THEN** its option records are no longer available and the bank bonus query remains subject to bank availability

#### Scenario: Forever panel request and fixture results
- **WHEN** a test requests a covenant landing panel with local stock source
- **THEN** the stock bootstrap forwards the load result independently of credits data and one-shot treasure picker notifications

### Requirement: Map refresh and signed remainder parity
Level 9 SHALL expose the selected map to quest refresh listeners and preserve the dividend sign for nonzero integer remainders.

#### Scenario: A different map becomes current
- **WHEN** an Era or Forever addon selects a map and calls QuestPOIUpdateIcons
- **THEN** a QUEST_POI_UPDATE listener can read the current map and its quest pins

#### Scenario: Negative dividend
- **WHEN** an addon calls bit.mod with negative seven and positive three
- **THEN** the result is negative one

### Requirement: Inspect and queue results follow client fixtures
Level 9 SHALL scope arena data to a ready inspection and emit social queue updates for changed groups only when fixture support is enabled.

#### Scenario: Inspection cleared
- **WHEN** a test clears inspection after reading a bracket
- **THEN** the previous rating is unavailable

#### Scenario: Explicit social group change on Era
- **WHEN** an enabled social queue fixture gains a group with a new queue entry
- **THEN** listeners receive its GUID and added count without installing Quick Join APIs

### Requirement: Isolated Forever module exports
At level 9 a Forever addon Lua file SHALL resolve relative imports from successful earlier Lua returns within the current TOC load only.

#### Scenario: Nested addon load
- **WHEN** a consumer loads another addon before repeating a relative import
- **THEN** its original module retains its identity and no export from the nested load leaks into its lookup

#### Scenario: Invalid or premature import
- **WHEN** a file requests an unknown, later or traversal path
- **THEN** no value is resolved and no filesystem lookup occurs

### Requirement: Fixture-only debug requests and legacy reads
Level 9 SHALL record eligible map and kiosk request arguments without changing the simulated location or starting a session and SHALL expose explicit legacy talent data.

#### Scenario: A debug object is ambiguous
- **WHEN** two fixture maps contain the requested object index
- **THEN** the previous valid request is unchanged

#### Scenario: Kiosk start with an enabled session fixture
- **WHEN** the addon supplies no arguments on Era or a valid duration on Forever
- **THEN** the session fixture records only the request

#### Scenario: Era point budget
- **WHEN** a talent fixture supplies a budget and an unspent count
- **THEN** the two queries read their respective values independently

### Requirement: Eligible requests stay independent of outcomes
Level 9 SHALL record supported item and PvP requests against matching fixtures without granting rewards, consuming items or joining queues.

#### Scenario: Reforge restore
- **WHEN** a test requests restoration on a selected Era item with an existing reforge
- **THEN** the recorded request identifies the item and restore option and leaves the item unchanged

#### Scenario: Configured PvP destination
- **WHEN** a test requests an eligible Forever world battlefield by ID
- **THEN** the request identifies the battlefield and membership stays unchanged

### Requirement: Client-specific queue and kiosk settings
Level 9 SHALL keep queue membership, matchmaking eligibility and kiosk session state independent.

#### Scenario: Era queue snapshot
- **WHEN** a test supplies a queue membership flag on Era
- **THEN** the membership query reflects that flag without adding playlist controls

#### Scenario: Forever experience selection
- **WHEN** a configured BlizzCon fixture selects another supported experience
- **THEN** the local selection changes without starting a session

### Requirement: Profile and expansion snapshot changes
Level 9 SHALL expose committed profile and expansion data during their callbacks.

#### Scenario: A profile finishes loading
- **WHEN** a profile snapshot moves from explicitly unloaded to loaded
- **THEN** listeners see the new rows once and repeated settings writes do not signal a load

#### Scenario: Expansion trial upgrade
- **WHEN** consecutive player expansion snapshots increase the account level and explicitly end the trial
- **THEN** listeners receive current and previous level pairs followed by true

### Requirement: Era inspection and pending team selection
Era SHALL scope inspected talent queries to the ready inspection and retain a matching arena team report selection locally.

#### Scenario: Inspection cleared
- **WHEN** a caller requests an inspected talent after clearing inspection
- **THEN** no player or pet talent row is returned

### Requirement: Local display and diagnostic state
Level 9 SHALL expose the cinematic override independently of playback and retain frame text only in an explicitly enabled bounded buffer.

#### Scenario: Dialog closes
- **WHEN** the override is disabled while a cinematic plays
- **THEN** playback remains active and the override state is false

#### Scenario: Diagnostic capture spans frames
- **WHEN** an opted-in test appends strings on separate frames within the byte limit
- **THEN** the fixture retains their concatenation until cleared

### Requirement: Explicit display predicates and queue requests
Level 9 SHALL use supplied resistance results and distinguish Forever display predicates and queue requests from service outcomes.

#### Scenario: Rated queue request
- **WHEN** an eligible fixture requests a supported rated queue
- **THEN** the selected kind is recorded without entering a match

### Requirement: Temporary addon call environment
Level 9 SHALL restore an addon closure's environment after a protected call, preserve all result slots and keep the FrameXML logging flag local.

#### Scenario: The called addon function raises an error
- **WHEN** an addon function fails inside a temporary environment
- **THEN** the call returns false and the error object and restores the original environment

### Requirement: Virtual conduit selection and independent requests
Forever SHALL keep virtual conduits separate from held bag items and record eligible queue, archaeology and kiosk requests without completing them.

#### Scenario: Clear the collection cursor
- **WHEN** the selected conduit has a unique configured virtual ID and the cursor clears
- **THEN** the listener receives the previous virtual ID and the bag item remains in place

#### Scenario: Request a playlist
- **WHEN** an eligible idle lobby fixture receives a valid playlist request
- **THEN** the trace contains the requested playlist and queue membership stays unchanged

### Requirement: Scenario snapshots and legacy service fixtures
Level 9 SHALL return independent scenario icon and tiered spell lists and read configured battleground eligibility by list index on both clients.

#### Scenario: Report privacy
- **WHEN** an enabled and unthrottled Era feedback form submits a string
- **THEN** only the API name enters the transient request trace

#### Scenario: Scenario progress
- **WHEN** a configured scenario progresses to another step and then completes
- **THEN** the step callback marks the change and completion fires once with the configured rewards

### Requirement: Controlling seat power snapshots
Level 9 SHALL expose configured finite vehicle aim power in the controlling seat and record scalar aim requests separately.

#### Scenario: Power request preserves the snapshot
- **WHEN** the controlling seat requests a different power
- **THEN** the recorded request contains the new value and the getter still reports the configured value

### Requirement: Era role and bonus roll notifications
Level 9 SHALL expose Era bonus roll messages and active group role changes from configured snapshots.

#### Scenario: New dominant talent tree
- **WHEN** a different tree leads in spent points within the same Era group and the explicit role changes without a selected specialization override
- **THEN** the event supplies the group and new role after the state change

#### Scenario: Bonus roll result with no currency
- **WHEN** a fixture reports an item result without a currency ID
- **THEN** the nine positions retain the absent seventh field and no reward is granted

### Requirement: Era shared engine notifications
Level 9 SHALL distinguish supplied Era proposal outcomes and expose committed specialization and trait changes to listeners.

#### Scenario: Proposal replaced by an explicit result
- **WHEN** a pending proposal ends with a supplied success or failure
- **THEN** the matching result fires once and finder availability stays unchanged

#### Scenario: Era specialization selection
- **WHEN** the selected index changes between distinct unlocked tabs in one active group
- **THEN** the callback supplies the player token and can query the new selection

#### Scenario: Consecutive trait maps
- **WHEN** tree and entry records change or disappear between two explicit Era maps
- **THEN** listeners receive affected IDs in sorted order per map and a repeated snapshot stays silent

### Requirement: Temporary addon scope switching
For a directly calling addon closure under pcallwithenv, level 9 SHALL report the current scope, test global identity and allow a switch to the addon globals.

#### Scenario: Reentrant scoped call
- **WHEN** the same function switches to globals in a nested invocation
- **THEN** the outer invocation resumes with its own scope and the original environment is restored at exit

#### Scenario: Stock source exclusion
- **WHEN** the scoped call targets a function from a Blizzard addon path
- **THEN** the runner leaves the function and its environment unchanged

### Requirement: Stock restricted execution checks for addon callers
Level 9 SHALL use the pinned restricted execution functions for ordinary addon calls when all three exports and the matching infrastructure are available.

#### Scenario: Direct closure call
- **WHEN** ordinary addon code supplies a writable restricted table and a closure body
- **THEN** the stock rejection reaches the caller without running the body or changing frame protection

#### Scenario: Isolated initialization
- **WHEN** the restricted execution module initializes
- **THEN** the host string metatable and its method lookup remain unchanged

#### Scenario: Incomplete module
- **WHEN** any of the three public exports is missing
- **THEN** the loader keeps all three fallback providers

### Requirement: Caller-specific secret access and value checks
Level 9 SHALL keep a function's relinquished secret access separate from its simulated security status and reject secure value claims for insecure callers.

#### Scenario: Sibling closures
- **WHEN** a simulated stock function drops access
- **THEN** its access query returns false and a different function keeps its prior permissions

#### Scenario: Unknown value provenance
- **WHEN** a simulated secure caller asks about the taint of a value
- **THEN** the caller gets no invented decision or owner and the default path records the call

### Requirement: Explicit spectator and housing data
Level 9 SHALL answer explicit spectator flags on both clients and deliver housing acquisition notices only for enabled housing snapshots.

#### Scenario: One-shot notice
- **WHEN** an enabled snapshot supplies a valid toast type and name without an icon
- **THEN** the callback retains the empty icon slot and the snapshot does not retain the notice

### Requirement: Shared native catalog and pet changes
Level 9 SHALL publish updated cooldown and transmog catalogs before callbacks on both clients and signal explicit pet tree changes.

#### Scenario: Same pet changes tree
- **WHEN** two snapshots give different tree names for the same pet GUID
- **THEN** the listener receives one PET_SPECIALIZATION_CHANGED with no arguments

### Requirement: Era stock macro editor load
Level 9 SHALL load the available pinned Classic macro editor through its own TOC and XML on demand.

#### Scenario: Stock editor requested
- **WHEN** the caller loads Blizzard_MacroUI with the pinned Era source
- **THEN** the editor and its save handler exist before the addon loaded event

### Requirement: Era generic configuration lifecycle
Level 9 SHALL publish generic configuration additions and removals between explicit maps independently of class loadout access.

#### Scenario: Replace a complete generic configuration
- **WHEN** a complete generic configuration replaces another ID
- **THEN** the listener receives the new detached record, the removed ID and one list update

### Requirement: Idle widget readings with context
Level 9 SHALL scope raised level and secret prevention readings to supported idle widgets and report defaults outside those contexts.

#### Scenario: Change frame order
- **WHEN** a fresh anonymous Frame is raised and its raised level is queried
- **THEN** the query reports default use

### Requirement: Dedicated mana changes
Level 9 SHALL deliver UNIT_MANA with the unit token on a change between two numeric mana readings for the same unit.

#### Scenario: Secondary mana changes
- **WHEN** energy stays the primary resource and the unit loses secondary mana
- **THEN** the listener can read the new mana during the callback

### Requirement: Explicit execution taint
Level 9 SHALL propagate explicit forceinsecure calls through nested calls and restore the prior path at secure call and engine callback boundaries.

#### Scenario: A callback forces taint and raises an error
- **WHEN** a secure call runs a callback that forces taint and throws
- **THEN** the registered error handler receives the error and the caller retains its previous execution state

### Requirement: Stock Forever combat previews
The runner SHALL use the pinned Forever inbound formatter for supplied combat preview records without starting protected event processing.

#### Scenario: Supply a cast preview
- **WHEN** a caller provides a filter and a synthetic successful spell cast
- **THEN** the stock bridge returns formatted text and colors without publishing the private processor or outbound namespace

### Requirement: Stock dump handler with a data-only formatter
The level 9 loader SHALL preserve both stock dump handlers' warning checks and use only the existing offline formatter.

#### Scenario: Function text supplied
- **WHEN** an enabled stock dump handler receives a function expression
- **THEN** the formatter reports unsupported input without invoking the function

### Requirement: Local Forever UI requests
Level 9 SHALL expose item interaction attempts, visible quest faction reward processing and subscription prompt responses without simulating service completion.

#### Scenario: Item replaced after selection
- **WHEN** the selected slot contains another item at request time
- **THEN** the harness records no request for the replacement

#### Scenario: Subscription response
- **WHEN** an explicit prompt receives a valid response enum
- **THEN** the harness records the prompt and response without opening a store or browser

### Requirement: Stock listing comment reference
Level 9 SHALL connect the stock premade listing comment box to user edits, creation field clearing and active entry copying on both clients.

#### Scenario: Update and restore a listing
- **WHEN** a player edits the comment, updates the listing, clears creation fields and copies the active entry
- **THEN** the registered box shows the updated comment and unrelated boxes stay unchanged

### Requirement: Mouselook override request
Level 9 SHALL expose the last mouselook override request without dispatching input.

#### Scenario: Optional command
- **WHEN** the caller supplies only a valid key
- **THEN** the request retains the normalized key and the normal binding remains unchanged

### Requirement: Character catalog and Eclipse snapshot notifications
Level 9 SHALL deliver changed random dungeon lists on both clients and explicit Eclipse direction changes on Era.

#### Scenario: Disabled dungeon finder
- **WHEN** known random dungeon IDs change order on Era
- **THEN** LFG_UPDATE_RANDOM_INFO has no arguments and listeners read the new order while the finder stays disabled

#### Scenario: Known direction changes
- **WHEN** Era changes between distinct sun, moon or none values
- **THEN** ECLIPSE_DIRECTION_CHANGE carries the new direction exactly once

### Requirement: Model preview icon requests
Level 9 SHALL retain the latest ReplaceIconTexture file ID or path per preview on both clients.

#### Scenario: Preview reuse
- **WHEN** two models share a source and one replaces its icon
- **THEN** only that preview carries the requested asset and selecting or clearing its source resets the request

### Requirement: Color override snapshots
Level 9 SHALL compare complete maps of ColorOverride keys to RGB triples on both clients.

#### Scenario: Replace a map
- **WHEN** added, changed or removed keys differ from the previous map
- **THEN** each changed key produces one COLOR_OVERRIDE_UPDATED in numeric order

#### Scenario: Reset all colors
- **WHEN** a nonempty map is replaced with false
- **THEN** one COLOR_OVERRIDES_RESET fires without arguments

#### Scenario: Invalid map
- **WHEN** a key or RGB triple is invalid
- **THEN** the previous state remains intact and no change is published

### Requirement: Explicit glyph and rune slot transitions
Level 9 SHALL compare supplied slots without adding client APIs.

#### Scenario: Era glyph changes
- **WHEN** two explicit Era glyph slot maps differ
- **THEN** listeners receive additions, replacements and removals in slot order independently of spell use

#### Scenario: Restricted Forever rune payloads
- **WHEN** rune type and readiness change with all secrets enabled on Forever
- **THEN** both rune events carry secret arguments and GetRuneType stays unavailable

### Requirement: Era research and map notifications
Level 9 SHALL accept explicit Era survey outcomes and map open notifications independently of panel functions.

#### Scenario: Survey and map inputs
- **WHEN** an Era test supplies a valid survey outcome and a map follower type
- **THEN** the corresponding callbacks carry four numbers and one follower type respectively without adding service APIs

#### Scenario: Era closes research
- **WHEN** archaeologyOpen changes from true to false
- **THEN** the runner emits ARCHAEOLOGY_CLOSED once without arguments

### Requirement: Era player snapshot listeners
Level 9 SHALL deliver Era honor, faction and gliding changes from explicit snapshots.

#### Scenario: Same player changes
- **WHEN** an eligible neutral player becomes Horde or Alliance or an enabled player's explicit honor amount changes
- **THEN** listeners receive the corresponding success boolean or player token without an inferred level update

#### Scenario: Era glide listener samples
- **WHEN** two consecutive consistent samples specify both glide booleans
- **THEN** only changed values trigger callbacks and the glide query stays absent

### Requirement: Explicit Era finder preferences
Level 9 SHALL support supplied checkbox and collapse maps on Era without enabling queue access.

#### Scenario: Local preferences change
- **WHEN** a test enables a known dungeon and collapses its group
- **THEN** getters refill independent output tables with the selected dungeon and matching header members while queues remain unchanged

#### Scenario: Missing preference data
- **WHEN** an Era fixture omits one of the maps
- **THEN** its matching getter and setter retain unresolved reporting

### Requirement: Era catalog detail opt-in
Level 9 SHALL reuse the existing dungeon detail queries on Era only when the fixture sets catalogDetails to true.

#### Scenario: Explicit catalog
- **WHEN** an Era test supplies a catalog with details enabled
- **THEN** reward links, cap tuples, encounter progress, configured best choice and ordered random pools use the supplied dungeon IDs without joining a queue

#### Scenario: Catalog details omitted
- **WHEN** the Era fixture omits or disables catalogDetails
- **THEN** the nine queries retain their unresolved results and call reporting

### Requirement: Explicit scenario and flexible raid catalog queries
Level 9 SHALL read supplied scenario and flexible raid lists independently of each other and active queues.

#### Scenario: Known catalog
- **WHEN** a test supplies ordered dungeon IDs and optional best choices
- **THEN** scenario order, random scenario details, counts and best choices reflect their respective fixtures without changing queue state

#### Scenario: Missing catalog
- **WHEN** a test omits a list
- **THEN** its queries remain unresolved and leave caller tables unchanged

### Requirement: Report restricted addon calls outside combat
Level 9 SHALL record insecure calls to SetMoveEnabled, SetTurnEnabled, Stuck and PortGraveyard without applying game effects.

#### Scenario: An addon makes a protected call at load
- **WHEN** addon code calls a secure-only function before a hook runs
- **THEN** the next clean check reports the blocked action even if taint is allowed

#### Scenario: Simulated stock caller
- **WHEN** secure stock code calls one of these functions
- **THEN** the result remains unresolved and the harness does not record an addon denial

### Requirement: Consume explicit gamepad allowances
Level 9 SHALL consume each supplied mouse allowance once for valid addon calls, record denied attempts for clean checks and leave actual input untouched.

#### Scenario: A click needs both allowances
- **WHEN** the addon attempts a click with down allowed and up denied
- **THEN** the clean check reports the blocked click and the down allowance remains available

#### Scenario: The test supplies no allowance
- **WHEN** an addon requests a wheel action without a wheel allowance in the map
- **THEN** the call remains unresolved

### Requirement: Cycle eligible targets across factions
Level 9 SHALL use the existing nearest-unit order without a hostility filter for TargetNearest on both clients.

#### Scenario: Reverse from the nearest target
- **WHEN** the first eligible unit is selected and TargetNearest(true) runs
- **THEN** the last eligible unit becomes the target

### Requirement: Read a Forever Remix artifact snapshot
Level 9 SHALL expose explicit Forever artifact state without activating a season. It SHALL preserve documented optional return positions and isolate returned art from stored values.

#### Scenario: Clear the panel selection
- **WHEN** an addon clears a selected artifact
- **THEN** the current item, art, specialization and tree are absent while slot and camera queries retain their results

#### Scenario: Reject a malformed snapshot
- **WHEN** a replacement contains an invalid slot value
- **THEN** the runner rejects it before changing the previous snapshot

### Requirement: Keep Forever lobby flags independent
Level 9 SHALL expose supplied Forever party flags for fast login, match search and prematch without changing the game mode.

#### Scenario: Clear fast login
- **WHEN** a test supplies all three flags and an addon clears fast login
- **THEN** fast login is false and the other two flags keep their values

#### Scenario: Omit fast login
- **WHEN** the party snapshot omits fast login and an addon tries to clear it
- **THEN** the fast login query remains unresolved

### Requirement: Record Era auction bid intent
Level 9 SHALL record the requested visible Era auction row and positive integer copper amount for an open list or bidder view without changing money or auction results.

#### Scenario: Filtered browse view
- **WHEN** an addon bids on the first visible row of a filtered page
- **THEN** the request identifies that row and its supplied item ID

#### Scenario: Auction house closes
- **WHEN** an addon closes the auction house after a bid attempt
- **THEN** the recorded request clears and subsequent bids while closed leave it absent

### Requirement: Exercise probe and panel checks with representative level 9 data
Level 9 probe dry runs SHALL use the same census data as the entry runner. Forever restriction checks SHALL verify panel requests with both packaged and pinned providers.

#### Scenario: Closed timeline dry run
- **WHEN** the Forever probe reads the timeline with Edit Mode closed
- **THEN** the test verifies addition and cancellation within one call

#### Scenario: Restricted Forever account
- **WHEN** the auction and crafting handlers run while restricted
- **THEN** the test verifies both error messages and auction closure with no panel requests

### Requirement: Simulate explicit directional target searches
Level 9 SHALL use the latest requested direction and faction to select the nearest eligible candidate within a supplied full cone width on finish. Without a fixture width the calls SHALL remain unresolved.

#### Scenario: Search crosses zero
- **WHEN** a candidate bearing near 2π lies within half the cone width of a facing near zero
- **THEN** the candidate participates in the search

#### Scenario: Replace input during a search
- **WHEN** a new input snapshot replaces one with an unfinished search
- **THEN** finishing the old search leaves the target unchanged

### Requirement: Simulate Forever trophy snapshots independently of panel availability
Level 9 SHALL distinguish catalog indices from trophy IDs and preserve the saved selection unless an unlocked save has an explicit successful result.

#### Scenario: Preview a locked trophy
- **WHEN** an addon previews a locked ID and reverts the appearance
- **THEN** the preview returns to the saved ID and the saved selection stays unchanged

#### Scenario: Supply a successful replacement
- **WHEN** an addon saves an unlocked ID with a true result
- **THEN** replacement listeners see the new saved ID without loading the excluded panel

### Requirement: Trace Forever spectator intent separately from target snapshots
Level 9 SHALL use explicit Forever PvP spectator state for target and quality reads. Start, change and leave requests SHALL preserve the supplied target and game mode until a new snapshot arrives.

#### Scenario: Cycle backwards
- **WHEN** an active spectator requests a change with false
- **THEN** the recorded direction is previous and the target stays unchanged

#### Scenario: Read slot zero
- **WHEN** the target has a quality of zero for slot zero
- **THEN** the quality query returns zero

### Requirement: Keep explicit Era dungeon selections separate from queues
Level 9 SHALL maintain distinct pending dungeon IDs in insertion order per supplied Era category without enabling finders or changing queue state.

#### Scenario: Clear one category
- **WHEN** the addon clears a category in an explicit Era selection map
- **THEN** other categories and checkbox preferences retain their values and no queue event fires

#### Scenario: Omit the selection map
- **WHEN** the addon attempts to select a dungeon without an Era selection map
- **THEN** the call remains unresolved

### Requirement: Track frozen table identity and snapshot changes
Level 9 SHALL recognize a marked table by identity and report changes to its metatable or surviving shallow contents at clean checks. The freeze operation SHALL retain its defaulted classification.

#### Scenario: Repeated freeze after overwrite
- **WHEN** an addon replaces an existing field and freezes the same table again
- **THEN** the clean check detects the change against the original snapshot

#### Scenario: Delegated assignment
- **WHEN** a preexisting new-index handler forwards a write to a different table
- **THEN** the original table stays clean

#### Scenario: Weak entries
- **WHEN** collection removes an unreferenced weak entry from a frozen table
- **THEN** the snapshot allows its collection and the clean check passes
- **AND** replacing a retained entry still fails the check

### Requirement: Read explicit legacy service results
Level 9 SHALL expose supplied flexible raid rows on both clients, tier spell lists on Forever and offer arena points and suppressed product counts on Era. Trial boost and Era countdown requests SHALL record intent without granting or starting anything.

#### Scenario: Index a flex raid
- **WHEN** the same index has different IDs in the scenario and flex lists
- **THEN** the flexible raid query returns the flex ID and corresponding dungeon fields

#### Scenario: Modify returned spells
- **WHEN** an addon edits a returned tier spell list
- **THEN** the next read returns the original fixture values

### Requirement: Preserve optional legacy talent intent
Level 9 SHALL capture ordered talent requests with explicit legacy action fixtures and preserve learned ranks and cursor state.

#### Scenario: Reject a batch
- **WHEN** an addon submits multiple talent IDs with a false learning result
- **THEN** the trace preserves the supplied order and the call returns false

### Requirement: Apply visible quest item cooldowns on both clients
Level 9 SHALL start a configured item cooldown for an eligible visible quest row.

#### Scenario: Repeat use before expiry
- **WHEN** the same item is used during its active cooldown
- **THEN** the start time stays unchanged and no additional cooldown event fires

### Requirement: Capture transient atlas and PvP requests
Level 9 SHALL record atlas debug names on both clients, eligible rated arena requests on Forever and prior PvP talent IDs on Forever with legacy actions enabled.

#### Scenario: Inspect an atlas
- **WHEN** the debug command receives a single nonempty atlas name
- **THEN** the snapshot exposes the name and retains existing simulated clipboard text

#### Scenario: Request a rated arena
- **WHEN** Forever allows rated arenas and an addon calls JoinArena without arguments
- **THEN** the rated request identifies the arena and queue membership stays unchanged

#### Scenario: Reload after requesting removal
- **WHEN** a Forever addon requests removal of a PvP talent and reloads
- **THEN** the request trace clears and available points stay unchanged

### Requirement: Sort configured Forever battleground rows
Level 9 SHALL sort Forever battlegrounds by explicit finite ranks and preserve the selected battlemaster.

#### Scenario: Move a selected battleground
- **WHEN** an addon sorts a catalog containing ranked and unranked rows
- **THEN** indexed queries use ascending rank, keep ties stable and put unranked rows last
- **AND** the battlemaster still refers to the same row

#### Scenario: No ranking evidence
- **WHEN** no row has a rank
- **THEN** the sort stays unresolved and the catalog retains its input order

### Requirement: Record Forever dialog and authentication requests
Level 9 SHALL expose the request arguments of configured prototype dialogs and capture Discord refresh intent on enabled authorized Forever fixtures.

#### Scenario: Select an unknown dialog option
- **WHEN** an addon requests an option outside the configured indices for that instance
- **THEN** the request stays unresolved and the recorded list stays unchanged

#### Scenario: Remove a configured dialog
- **WHEN** an addon requests removal after choosing an available option
- **THEN** the trace retains the requests in order and the fixture controls dialog lifetime

#### Scenario: Refresh an authorized account
- **WHEN** an enabled authorized fixture receives a zero-argument refresh
- **THEN** the request flag is set and the account identity and authorization stay unchanged

### Requirement: Inspect refreshed Forever item colors
Level 9 SHALL expose a copied map of resolved item quality RGB triples through ctx.itemTextColors for Forever font strings.

#### Scenario: Refresh one visible line
- **WHEN** a quality override changes and the stock scrolling frame refreshes a visible line with a history entry
- **THEN** the line reflects the new RGB values and an unrefreshed line retains its old values
- **AND** source markup and the base text color stay unchanged

#### Scenario: Replace tagged text
- **WHEN** a font string receives plain text
- **THEN** its previous quality colors are absent

### Requirement: Preserve stock debug guards without executing commands
With pinned source level 9 SHALL use the stock script and table inspection guards and SHALL keep command text inert.

#### Scenario: Script permissions denied
- **WHEN** a debug command requires the dangerous script warning
- **THEN** the stock command requests the warning and no request is recorded

#### Scenario: Inspect data by path
- **WHEN** an allowed table inspection names a table through raw identifier keys
- **THEN** the character snapshot records the path without retaining or displaying the table

#### Scenario: Reject expressions
- **WHEN** the inspector receives a function call or a key available only through a metatable
- **THEN** the request stays unresolved and the function and metamethod never run

### Requirement: Load the direct Era outfit callback
With pinned Era UI source level 9 SHALL expose the registered stock outfit callback without synthesizing a slash alias.

#### Scenario: Toggle an outfit by player index
- **WHEN** an addon invokes the callback with a forced outfit index and then repeats the index without the prefix
- **THEN** the matching fixture outfit is selected and the equipped outfit is restored
- **AND** the slash command hash has no synthetic outfit entry

### Requirement: Trace silence requests for known members
Level 9 SHALL record ordered channel and party silence requests on both clients for known fixture members without changing roster flags.

#### Scenario: A local index differs from the display index
- **WHEN** a channel silence call identifies a known roster member by local channel index
- **THEN** the trace records the corresponding channel name and supplied boolean flag

#### Scenario: Address a member of another roster
- **WHEN** a party request specifies a member who appears only in a channel roster
- **THEN** the request stays unresolved and the trace remains unchanged

### Requirement: Isolate transient client requests
Level 9 SHALL distinguish configured player and pet specialization requests on Forever, retain the Era index format and clear transient requests on character reset and reload.

#### Scenario: Select a pet index
- **WHEN** the supplied pet specialization exists and the pet flag is true
- **THEN** the trace records that index and flag without altering either specialization

#### Scenario: Begin a new session
- **WHEN** the character resets or reloads after a specialization, atlas, table inspection or silence request
- **THEN** none of those requests remain in the character snapshot

### Requirement: Quest pin overlap request history
Level 9 SHALL record ordered calls to SetPOIIconOverlapDistance and SetPOIIconOverlapPushDistance on both clients only when quests.tracePOIOverlap is true and the sole argument is a nonnegative integer.

#### Scenario: Addon sets both distances
- **WHEN** a test enables tracing and calls both setters
- **THEN** poiOverlapRequests contains each API name and index in call order without moving pins or firing a quest update

#### Scenario: Reset or reload
- **WHEN** the character resets or reloads
- **THEN** the previous requests are absent

### Requirement: Shared survey answer scale
Level 9 SHALL accept a nonempty dense list of nonempty labels in player.gmSurveyAnswers for one or more survey questions without individual answers on Era and Forever.

#### Scenario: Shared answer scale
- **WHEN** an author configures three shared labels
- **THEN** GMSurveyNumAnswers() reports three as chosen, every question exposes the third label at index three and submission rank two selects it

#### Scenario: Individual answers
- **WHEN** questions have individual answer lists
- **THEN** the count remains unknown and mixing in a shared list fails validation before state changes

### Requirement: Pet book and trade currency request traces
Level 9 SHALL retain ordered requests only for opted-in fixtures, report matched calls as chosen and clear the traces on reset and reload.

#### Scenario: Pet spellbook request
- **WHEN** a pet with traceSpellbookActions enabled receives SetSpellbookPetAction with a positive integer slot and a positive integer or nonempty string target
- **THEN** petSpellbookRequests retains both arguments without changing the pet bar or cursor on either client

#### Scenario: Currency offer
- **WHEN** SetTradeCurrency receives a positive integer type and a nonnegative integer amount in an open Forever trade with traceCurrency enabled
- **THEN** tradeCurrencyRequests records both values without changing balances or acceptance or firing trade events

#### Scenario: Unsupported request
- **WHEN** a fixture is absent, the argument shape is invalid or the trade is still pending
- **THEN** the call retains empty-call reporting and creates no record

### Requirement: Era arena season and roster preferences
Level 9 SHALL report explicit Era previous-season and offline roster booleans as chosen and preserve empty-call reporting when unavailable.

#### Scenario: Team format changes
- **WHEN** the previous season used teams and the current one does not
- **THEN** GetPreviousArenaSeasonUsesTeams returns true independently of the current season

#### Scenario: Offline roster switch
- **WHEN** an enabled Era team catalog has an explicit offline preference and the addon changes it
- **THEN** the getter reflects the new boolean without changing selection or emitting a roster update

#### Scenario: Forever snapshot
- **WHEN** a test sets either Era preference on Forever
- **THEN** validation fails and the three Era APIs remain absent

### Requirement: Confidence for recorded outbound requests
Level 9 SHALL put addon calls that record channel silence, quest pin overlap, specialization removal, survey, support or Discord authorization, refresh and lobby requests in chosenDefaults by API name only.

#### Scenario: Addon verifies an outbound request
- **WHEN** the addon records these requests and the scenario passes
- **THEN** confidence cannot exceed PARTIAL and a HIGH gate fails without disclosing request arguments

#### Scenario: Test setup records a request
- **WHEN** only test code calls the request provider
- **THEN** that request does not lower addon confidence

### Requirement: Client-specific quest pin lookup and sound clearing
Level 9 SHALL report matched raw pin lookup on Era and pending quest sound clearing on Forever as chosen behavior. Unmatched calls SHALL retain empty-call reporting.

#### Scenario: Collapsed header
- **WHEN** an Era quest remains on the selected map under a collapsed header
- **THEN** its one-based GetQuestPOIs index yields the quest ID even though the visible query skips it

#### Scenario: Pending quest sound
- **WHEN** a Forever addon clears a configured auto-accept kit
- **THEN** later play calls produce no new sound until a kit is supplied again and existing handles remain active

### Requirement: Explicit spectator observations and legacy player form
Level 9 SHALL use explicit spectator snapshots on both clients and the existing player aura preference for the Era legacy form query. Matched requests and reads on these paths SHALL report chosen behavior.

#### Scenario: Spectator target remains stable
- **WHEN** a spectator requests another target or leaves
- **THEN** only request intent changes, target reads stay detached and reload clears intent

#### Scenario: Missing spectator state
- **WHEN** a request lacks the required spectator state
- **THEN** Era retains empty reporting and Forever retains default reporting without activating a mode

#### Scenario: Legacy form read
- **WHEN** an Era player and target have different explicit form preferences
- **THEN** WantsAlteredForm() reads the player and the global stays absent on Forever

### Requirement: Explicit Era PvP requests
Level 9 SHALL record configured Era team, skirmish and rated battleground requests without creating queues. Successful request traces and scheduled PvP responses SHALL report chosen behavior.

#### Scenario: Era arena selection
- **WHEN** a team season has a matching team and JoinArena receives its index followed by two literal ones
- **THEN** the request stores that team index until reload or snapshot replacement

#### Scenario: Era skirmish
- **WHEN** a configured skirmish is requested with a second argument of one
- **THEN** the request records a group and omission of that argument records a solo request

#### Scenario: PvP reply isolation
- **WHEN** a client requests configured PvP rewards and options
- **THEN** the next frame delivers the documented payloads only if the same snapshot remains current

### Requirement: Renderable widget classification
Level 9 SHALL treat C_Widget.IsRenderableWidget as a chosen query for current-client region objects on Era and Forever.

#### Scenario: Hidden button
- **WHEN** an addon hides a button and asks about the button and its texture
- **THEN** both remain renderable and the result limits confidence to PARTIAL

#### Scenario: Non-region objects
- **WHEN** an addon passes a font, animation, animation group or ordinary table
- **THEN** the query returns false without invoking addon methods

### Requirement: Isolated level 9 harness startup
The harness SHALL support bare widget setup without census frames and preserve the outer client's loader visibility when starting a nested run.

#### Scenario: No game data
- **WHEN** a test creates a level 9 widget client without optional game data
- **THEN** the widget namespace is isolated and startup does not require panel frames or combat audio metadata

#### Scenario: Nested Era client
- **WHEN** a test starts Era after another client hid its loaders
- **THEN** the runner uses the Era readiness provider and restores the previous loader visibility on return or error

### Requirement: Staged trainer opening
Level 9 SHALL treat zero-argument OpenTrainer as a chosen transition for an explicitly closed trainer on either client.

#### Scenario: Trainer callback reenters
- **WHEN** the addon opens a staged trainer and calls OpenTrainer again inside TRAINER_SHOW
- **THEN** the handler sees the open trainer and its services exactly once without a purchase

#### Scenario: No trainer supplied
- **WHEN** the addon calls OpenTrainer after CloseTrainer cleared the fixture
- **THEN** the call remains unsupported and no trainer appears

### Requirement: Explicit inventory alert refresh
Level 9 SHALL consume pending equipment alert values once on a zero-argument UpdateInventoryAlertStatus call and retain the broken item override.

#### Scenario: Multiple warnings change together
- **WHEN** a refresh changes two visible alert statuses
- **THEN** one UPDATE_INVENTORY_ALERTS handler invocation sees both new values

#### Scenario: Repair precedes refresh
- **WHEN** a repair clears an item's pending warning before the refresh
- **THEN** the refresh cannot restore that warning

### Requirement: Retained secret key audit
At level 9 on Era and Forever, an explicit clean check SHALL report retained secret keys on tables marked DisallowSecretKeys without exposing key contents or promoting the API from defaulted.

#### Scenario: Raw assignment persists
- **WHEN** a marked table retains a secret proxy as a key after raw assignment
- **THEN** the clean check fails even when taint is allowed

#### Scenario: Secret value has an ordinary key
- **WHEN** the marked table has only ordinary keys and a secret value
- **THEN** the key audit passes

### Requirement: Arrow callout acknowledgement trace
Level 9 SHALL capture chosen acknowledgement requests for explicitly supplied arrow callout IDs without changing game mode or inferring dismissal.

#### Scenario: Addon repeats a request
- **WHEN** the addon acknowledges a configured callout twice
- **THEN** both IDs appear in order in the current trace

#### Scenario: No matching ID
- **WHEN** an acknowledgement has the wrong arity or names an unconfigured ID
- **THEN** it remains unsupported and adds no request

### Requirement: Qualified kiosk request evidence
Level 9 SHALL record supported kiosk requests as chosen only within explicitly enabled session fixtures and leave service outcomes unchanged.

#### Scenario: Forever requests god mode
- **WHEN** an enabled Forever session receives a zero-argument EnableGodMode call
- **THEN** the session records the request without changing player abilities and replacing the account clears the flag

#### Scenario: Era starts a session
- **WHEN** an enabled Era session receives a zero-argument StartSession call
- **THEN** the harness records chosen intent and leaves Forever-only methods absent

### Requirement: Era legacy search request tracing
Level 9 SHALL allow an explicit Era browse fixture to record ordered legacy search requests as chosen intent without changing finder state.

#### Scenario: Addon browses with the configured IDs
- **WHEN** the addon requests a matching search followed by sorting, refresh, comment and leave
- **THEN** the trace retains each call and its arguments without updating the joined ID or emitting replies

#### Scenario: Unsupported selection
- **WHEN** the addon requests a different dungeon or tracing is off
- **THEN** the call remains defaulted and creates no trace entry

### Requirement: Era finder join intent
Level 9 SHALL support an opt-in Era trace of batch and single join requests without enabling finder services or changing the live queue fixture.

#### Scenario: Addon changes its selection after submitting
- **WHEN** an addon calls JoinLFG with selected dungeons and then clears them
- **THEN** the recorded batch retains the original ordered IDs

#### Scenario: Addon requests a single known dungeon
- **WHEN** JoinSingleLFG names a configured dungeon in the category
- **THEN** the trace records only that dungeon and leaves pending choices and queue events unchanged

### Requirement: Era arena charter intent
Level 9 SHALL trace valid arena charter requests only at a configured Era team season registrar without granting service effects.

#### Scenario: Addon buys and submits a charter
- **WHEN** a purchase uses a priced button index and an owner submits a matching filled arena petition
- **THEN** the trace retains the name and arguments of each request in order without spending money or creating a team

#### Scenario: Guild petition
- **WHEN** the supplied petition is for a guild
- **THEN** neither arena call adds a request

### Requirement: Macro fixture edit readback
Level 9 SHALL apply a valid edit to the selected macro fixture before notifying listeners, preserving omitted fields and the separate account and character ranges.

#### Scenario: Stock editor saves a changed body twice
- **WHEN** the Era stock editor saves a changed body and immediately saves again without another change
- **THEN** the probe observes exactly one edit and reads the changed body by slot and name

#### Scenario: Invalid or combat edit
- **WHEN** an edit targets an absent slot, supplies an invalid field type or occurs in combat
- **THEN** the supplied macros remain unchanged and no update event fires

### Requirement: Restricted tutorial combat readback
Level 9 SHALL expose chosen tutorial aura fields only during a restricted Forever tutorial combat callback.

#### Scenario: Nested aura refresh
- **WHEN** an aura callback supplies a nested refresh
- **THEN** the nested handler sees its own fields and the outer handler regains its original fields on return

### Requirement: Era faction selection intent
Level 9 SHALL record an eligible neutral Era player's requested faction without changing allegiance or emitting a success event on request.

#### Scenario: Request precedes confirmation
- **WHEN** the addon chooses Alliance for an eligible neutral player
- **THEN** the fixture retains ID 2 until a replacement player snapshot or reload and leaves confirmation to the supplied response

### Requirement: Inspect named font colors on both clients
Level 9 SHALL return copied named RGB triples through ctx.namedTextColors using the selected client's captured palette.

#### Scenario: Refresh named markup
- **WHEN** a font string receives new text or OnColorsUpdated
- **THEN** its snapshot reflects recognized named tags in the current text and preserves the base text color
- **AND** escaped, unknown and item quality tags produce no named entry

### Requirement: Forever stock aura frame map keys
With the pinned Forever UI loaded, level 9 SHALL reject normal reads and writes of absent secret keys in fresh stock aura group frame maps. General table security SHALL remain defaulted.

#### Scenario: Secret key in a new aura group
- **WHEN** code looks up or assigns a previously absent secret key in the group's frame map
- **THEN** the operation raises an error and leaves the map unchanged

#### Scenario: Secret value under a public key
- **WHEN** code stores a secret value under an ordinary aura ID
- **THEN** the map returns that value and permits removal

### Requirement: Record restricted target and outage attempts
When explicitly enabled, level 9 SHALL record each zero-argument TargetToggle, OutageDetected and ClearOutage attempt in order with the current combat flag. Both clients SHALL report request-only scope.

#### Scenario: Toggle during combat
- **WHEN** addon code calls TargetToggle during combat with the trace enabled
- **THEN** the record names the API and marks combat true without changing the target or asserting permission

#### Scenario: Unsupported argument or disabled trace
- **WHEN** an addon supplies arguments or the trace is disabled
- **THEN** no attempt is appended and the fallback diagnostics remain available

### Requirement: Synthetic kiosk availability
Level 9 SHALL use an explicit boolean in an enabled kiosk session to select synthetic login availability on both clients. Configured reads SHALL count as chosen answers.

#### Scenario: Enabled login fixture
- **WHEN** loginAvailable is true and Kiosk.GetKioskLoginInfo is called without arguments
- **THEN** the fixture returns three fixed dummy strings without reading account details

#### Scenario: Negative or absent evidence
- **WHEN** loginAvailable is false
- **THEN** the configured call returns no values
- **AND** removing the flag restores missing-call diagnostics

### Requirement: Forever wind debug binding requests
With the restricted request trace enabled, level 9 SHALL record the zero-argument wind debug binding call on Forever only. It SHALL leave menu state and permissions unchanged.

#### Scenario: Binding request during combat
- **WHEN** addon code calls C_Debug.ToggleWindDebugMenu without arguments during combat
- **THEN** the enabled Forever trace records the API and combat flag and confidence cannot exceed PARTIAL
- **AND** Era retains its unsupported-call diagnostic

### Requirement: Declared secure hook restrictions
Level 9 SHALL reject hooks on original client functions with a matching build declaration of SecureHooksAllowed=false. The coverage probe SHALL exclude these targets from successful hook coverage.

#### Scenario: Hooking a prohibited function
- **WHEN** addon code attempts to hook a prohibited global or namespace function
- **THEN** the call raises an error and the original function remains installed

#### Scenario: An unrelated method shares a name
- **WHEN** an addon hooks its own method with the same name
- **THEN** the hook runs after the original method and preserves its results

#### Scenario: Missing or stale permission data
- **WHEN** a function manifest lacks hook restrictions or names another build
- **THEN** its declarations do not block hooks

### Requirement: Forever legacy critter summon errors
Level 9 on Forever SHALL queue the supplied UI error on a legacy critter summon without changing the summoned companion.

#### Scenario: Explicit error fixture
- **WHEN** SummonRandomCritter runs with a configured petJournal.legacySummonError
- **THEN** UI_ERROR_MESSAGE delivers the supplied numeric type and string message once and the summoned GUID stays unchanged

#### Scenario: Unknown error
- **WHEN** the journal has no legacy summon error
- **THEN** the call reports a default and sends no invented error

### Requirement: Configured character bank flag slots on Forever
Level 9 on Forever SHALL deliver BANK_BAG_SLOT_FLAGS_UPDATED with the configured bankFlagSlot when a mapped character bank tab flag changes.

#### Scenario: Mapped tab
- **WHEN** the setter changes a mapped flag
- **THEN** the callback receives the supplied slot and reads the new value before the setter returns
- **AND** a repeated write of the same value emits no further callback

#### Scenario: Invalid mapping
- **WHEN** a Forever snapshot maps an account tab or supplies an invalid slot
- **THEN** the snapshot fails without replacing the prior mapping

#### Scenario: No mapping
- **WHEN** a Forever bag has no bankFlagSlot and its flag changes
- **THEN** the existing bag flag callback receives the bag index

### Requirement: Direct Era voice callback with explicit strings
Level 9 with pinned Era UI SHALL use the stock voice callback when a fixture supplies nonempty leave and syntax strings. It SHALL preserve the missing alias and avoid creating global strings.

#### Scenario: Help and leave
- **WHEN** the addon calls the callback with an empty message and then the supplied leave word in a different case
- **THEN** it displays the supplied syntax and deactivates the active channel through the stock handler

#### Scenario: No strings
- **WHEN** the fixture is absent or reset
- **THEN** calls retain the unresolved response

#### Scenario: Invalid replacement
- **WHEN** a replacement omits either required string
- **THEN** it fails before changing the active snapshot

### Requirement: Legacy battleground point defaults
Level 9 SHALL return two numeric defaults for GetBattlegroundPoints on both clients without assigning modeled or measured credit.

#### Scenario: Team point query
- **WHEN** the addon queries either team without an override
- **THEN** the default provider returns zero for both current and maximum points and reports the defaulted call

### Requirement: Recorded window query fixtures
Level 9 SHALL read trainer requirements by visible index and Forever auction metadata by exact key.

#### Scenario: Recorded window query fixtures
- **WHEN** a trainer row is hidden or a filtered key result is missing
- **THEN** use visible indices and return nil for absent filtered metadata

### Requirement: Forever direction notification
Level 9 SHALL deliver an explicit Forever Eclipse direction string once without exposing an Era getter or replacing player state.

#### Scenario: Incoming direction
- **WHEN** a Forever test supplies a direction notice and then clears it
- **THEN** the listener receives the supplied string once and clearing sends nothing

### Requirement: Era incoming snapshot notifications
Level 9 SHALL support separate incoming account currency and auction replication notices on Era without adding the Forever service APIs.

#### Scenario: Repeated notices
- **WHEN** a test supplies the same Era notice twice
- **THEN** registered listeners receive two callbacks without arguments and legacy list state stays unchanged

### Requirement: Scene and club stream refresh callbacks
Level 9 SHALL expose updated fixture data to refresh listeners on both clients.

#### Scenario: Changed scene catalog
- **WHEN** one snapshot changes multiple scene catalog rows
- **THEN** listeners receive one zero-argument UI_MODEL_SCENE_INFO_UPDATED after installation

#### Scenario: Empty club stream result
- **WHEN** an enabled club with pending streams receives an explicit empty list for the same ID
- **THEN** listeners receive CLUB_STREAMS_LOADED with that ID once and can read the empty list

### Requirement: Chat service notices and channel retention
Level 9 SHALL store accepted incoming service lines before delivering the build-specific chat payload and preserve channel membership on a denied leave.

#### Scenario: Incoming player achievement
- **WHEN** an achievement line arrives with a sender and line ID
- **THEN** the listener can read its text by ID during the callback

#### Scenario: Forever channel refuses a leave
- **WHEN** LeaveChannelByName targets a joined channel marked leavePrevented
- **THEN** the client emits CHAT_MSG_CHANNEL_LEAVE_PREVENTED with the name alone and retains the channel

### Requirement: Service state refreshes
The level 9 harness SHALL distinguish chat server transitions from Battle.net, preserve existing membership on a failed block and expose updated club, guild and voice state before callbacks.

#### Scenario: Block capacity
- **WHEN** a new Battle.net block is requested with a configured RID or CID capacity failure
- **THEN** the listener receives that failure type and the list stays unchanged

#### Scenario: Guild reward catalog
- **WHEN** the guild reward rows change without a request
- **THEN** listeners receive the catalog update and can read the new rows without a request reply

#### Scenario: Stable identities
- **WHEN** a club member changes presence or a voice member changes activity in the same parent
- **THEN** the update identifies that member and parent without inserting a new member

### Requirement: Gameplay refresh and confirmation paths
Level 9 SHALL publish changed gameplay state to listeners, distinguish incoming loot notices from inventory grants and require confirmation for merchant sales that remove an active trade timer.

#### Scenario: Merchant cancellation
- **WHEN** a player clears the cursor after the merchant requests trade timer confirmation
- **THEN** the merchant retains no purchase and the player keeps the item and money

#### Scenario: Vehicle exit
- **WHEN** a player exits a vehicle after a pitch change
- **THEN** the next player snapshot no longer contains the pitch

#### Scenario: Collection refresh
- **WHEN** several sources change collection state in one snapshot
- **THEN** the client delivers one collection refresh alongside the individual source callbacks

#### Scenario: Stable target
- **WHEN** the current target dies without a GUID change
- **THEN** the death callback fires once and an unchanged dead target does not repeat it

### Requirement: Service lifecycles and display callbacks
Level 9 SHALL associate voice, battleground, mail, quest, language and nameplate changes with their matching identities and client event shapes.

#### Scenario: Late playback update
- **WHEN** playback has stopped or failed and a start arrives for that utterance
- **THEN** the stopped request stays inactive and emits no start

#### Scenario: Expired challenge snapshot
- **WHEN** an expired challenge snapshot is reapplied
- **THEN** a response cannot accept the expired challenge

#### Scenario: Same quest reward refresh
- **WHEN** a current quest keeps its ID while an item changes
- **THEN** the listener receives the item refresh without another greeting

#### Scenario: Language reorder
- **WHEN** a player reorders the same languages
- **THEN** listeners receive the list change without a language permission change

### Requirement: Party and service callback attribution
Level 9 SHALL distinguish incoming party, trait and service notices from callbacks caused by local query actions.

#### Scenario: Token status and price
- **WHEN** a fixture announces a status change and an addon requests a market price
- **THEN** the listener observes the status notice separately from the price response

#### Scenario: Unchanged confirmation
- **WHEN** consecutive group snapshots contain the same pending confirmation ID
- **THEN** the second snapshot does not repeat the invitation prompt

### Requirement: Equipment warning decisions
Level 9 SHALL keep a refundable or bound tradeable item pending when an addon requests its equipment by name.

#### Scenario: Cancel a refundable item
- **WHEN** the addon cancels the pending destination slot
- **THEN** the source retains its refund eligibility and a later acceptance cannot equip it

#### Scenario: Accept a trade warning
- **WHEN** the pending source remains valid and the matching slot is accepted
- **THEN** the item loses its trade window and moves to that slot

### Requirement: External service warning attribution
The offline callback inventory SHALL exercise explicit auction, chat and bag overflow notices separately from local item actions.

#### Scenario: Optional auction identifier
- **WHEN** a formatted auction notification omits its auction identifier
- **THEN** the addon receives only the notification code and text

### Requirement: Attributable account and interaction observations
The catalog listener SHALL distinguish incoming account export results from local store operations and retain separate triggers for interaction closure.

#### Scenario: Duplicate purchase
- **WHEN** the probe requests an already purchased item before refunding it
- **THEN** the listener attributes the transaction error to the repeated request

#### Scenario: Runeforge departure
- **WHEN** the Forever probe closes a Runeforge interaction locally and leaves another through a snapshot
- **THEN** both triggers appear for the close event and the event counts once

### Requirement: Service and progression callback attribution
The event inventory SHALL retain the request or snapshot responsible for each observed service and progression callback.

#### Scenario: Token prompt and refusal
- **WHEN** the probe requests a token in a priced fixture and again with the market disabled
- **THEN** the report separates the confirmation prompt from the disabled result

#### Scenario: Recruitment support is unavailable
- **WHEN** matching build evidence reports that the recruitment system is unsupported
- **THEN** the report defers the limits response without hiding the availability signal or counting a delivered event

### Requirement: Collection and service notifications
Level 9 SHALL distinguish explicit service replies from changes to existing collection and pet battle records.

#### Scenario: Power metadata
- **WHEN** a Forever power record changes without an explicit learned ID
- **THEN** the listener receives a metadata refresh without a learned power announcement

#### Scenario: Pet battle health
- **WHEN** a Forever pet loses health between two battle snapshots
- **THEN** the callback supplies the signed change and the query returns the new health

#### Scenario: Token result
- **WHEN** a fixture supplies a redemption response
- **THEN** the listener receives the result and choice in that order without a transaction

#### Scenario: Repeated social error
- **WHEN** consecutive snapshots contain the same club error with clubs enabled
- **THEN** the repeated snapshot does not emit another error

### Requirement: Calendar and auction responses
Level 9 SHALL keep service errors distinct from successful updates.

#### Scenario: Calendar request ends with a player error
- **WHEN** a pending calendar operation clears with a named player error
- **THEN** the listener sees the pending state clear and receives the reason and player name

#### Scenario: Forever browse was dropped
- **WHEN** a fixture drops the next ready auction request
- **THEN** it emits a dropped message without publishing results or consuming a later browse failure

### Requirement: Activity callback attribution
The catalog probe SHALL exercise progression and chat changes through matching client fixtures.

#### Scenario: Trial money reaches the limit
- **WHEN** a trial fixture crosses its configured money cap
- **THEN** listeners receive the cap notice alongside the money update

#### Scenario: Forever pet battle message
- **WHEN** a combat log line arrives during an active pet battle
- **THEN** the chat event retains the Forever message signature

### Requirement: Explicit housing fixture observations
Level 9 SHALL keep housing disabled by default and report changes to supplied service state and stored decoration variants.

#### Scenario: Catalog refresh
- **WHEN** an enabled fixture supplies a new category and subcategory after an empty catalog
- **THEN** listeners receive the corresponding IDs and an unchanged snapshot does not repeat them

#### Scenario: Destroy a stored decoration
- **WHEN** a valid stored variant is destroyed
- **THEN** the listener can query its updated count using the compound key in the callback

#### Scenario: Blueprint response coverage
- **WHEN** the inventory exercises the local blueprint API on Forever
- **THEN** it distinguishes successful and failed responses without crediting Era with those callbacks

### Requirement: Instance and service listener payloads

Level 9 SHALL deliver build-specific instance welcomes and documented preference, map, journal, market, dye and Azerite callbacks from the matching fixture transitions or explicit responses.

#### Scenario: Raid entry after loading

- **WHEN** a named raid with reset data finishes loading
- **THEN** Era listeners receive split time and a lock flag and Forever listeners receive seconds and both flags

#### Scenario: Market response

- **WHEN** a black market snapshot supplies a winning bid notice
- **THEN** listeners receive the market and item IDs with the updated snapshot available

### Requirement: Separate addon interaction evidence

The inventory SHALL report directly invoked table methods and optional hook candidates as separate static evidence without changing the weighted coverage result.

#### Scenario: Guarded method and hook

- **WHEN** an addon invokes a censused table function and passes a literal name list through a hook helper
- **THEN** the inventory identifies the table call and hook candidates separately without treating a hook as a call

### Requirement: Explicit table mutations in level 9

Level 9 SHALL reject raw writes, metatable changes, insertion, removal, clearing and sorting through the wrapped library functions and their global aliases on frozen tables. It SHALL reject raw writes with secret keys on marked tables and retain the independent snapshot audits.

#### Scenario: Mutable copy of a frozen mixin

- **WHEN** an addon hooks a copied method on a frame
- **THEN** the hook runs on the frame and leaves the frozen mixin unchanged

#### Scenario: Secret key blocked before insertion

- **WHEN** an addon uses rawset with a secret key on a table marked DisallowSecretKeys
- **THEN** the wrapper raises an error without revealing the key or changing the table

#### Scenario: Unordered removal cannot partially change a frozen table

- **WHEN** an addon requests removal of the first element of a frozen array with more than one element
- **THEN** the operation fails before the tail replaces the first element

### Requirement: Keep interaction checks distinct from native effects

The harness SHALL distinguish a legacy auction hook from a completed post and SHALL expose zero-result widget methods on the censused receivers.

#### Scenario: Legacy auction notification

- **WHEN** an Era test invokes the guarded StartAuction hook path
- **THEN** listeners see the arguments and no auction or deposit is created

#### Scenario: Widget methods on an unrelated receiver

- **WHEN** a plain Frame looks up AdvanceTime, ResetInputMode, TakeActor or ZeroCachedCenterXY
- **THEN** the frame does not expose the method

### Requirement: Standalone timer isolation

A standalone clock SHALL run timer callbacks through the same execution path guard as a full client.

#### Scenario: A timer changes taint and fails

- **WHEN** a standalone timer changes its execution state and raises an error
- **THEN** the clock reports the error and restores its caller's prior execution state

### Requirement: Calibrate Level 9 against pinned observations
Calibration SHALL compare each target with its own uniquely matched build observation and fail on missing or stale evidence.

#### Scenario: Exercise an unresolved item and deferred callbacks
- **WHEN** a calibration run replays T2, W9, W16 and M16
- **THEN** it checks item tooltip return shapes, animation callback order, popup state and load event frame counts
- **AND** it leaves exact popup geometry and elapsed real time unverified

### Requirement: Preserve failed loads and observed frame order at Level 9
Level 9 SHALL keep missing items uncached and preserve the observed callback sequence on each target.

#### Scenario: Request information and data for an invalid item
- **WHEN** an addon queries and requests the same out-of-range unrecorded item before advancing
- **THEN** the load failure precedes the information failure and no successful refresh occurs

#### Scenario: Schedule a zero-delay timer in an update handler
- **WHEN** the newer Forever handler schedules the timer before the older frame counter runs
- **THEN** the timer observes one counter increment

#### Scenario: Show the reputation panel
- **WHEN** the panel initializes at its stock size
- **THEN** the scroll viewport height is 354 on Era and 409 on Forever

### Requirement: Preserve saved data by addon at Level 9
The runner SHALL restore dependency and load-on-demand saved variables once per owner after its files and before its ADDON_LOADED handler.

#### Scenario: A dependency updates its loaded counter
- **WHEN** the dependency updates its saved counter and a dependent addon loads
- **THEN** dependent files and handlers observe the same updated value

#### Scenario: An optional addon stays closed across a reload
- **WHEN** the optional addon loads again after an intervening session
- **THEN** the prior saved data remains available to its owner and per-character data stays isolated

### Requirement: Match measured Level 9 input widget structure
The runner SHALL expose the measured region order and draw layers for the panel button and input box templates and preserve natural text width during wrapping.

#### Scenario: Template supplies an intrinsic child
- **WHEN** the template installs a region under a placeholder key
- **THEN** the replaced placeholder does not contribute a child frame

### Requirement: Compare client interaction traces by build
Level 9 calibration SHALL compare event and binding query results including arity, cached tooltip lines and callbacks, and each captured reload session on its matching build.

#### Scenario: Non-unit event query
- **WHEN** an addon queries a registered lowercase event or an unknown name
- **THEN** the boolean result includes a second nil value

#### Scenario: Cached item link
- **WHEN** the probe sets the cached Hearthstone hyperlink
- **THEN** both clients show four lines and only Forever returns true and invokes the item processor

#### Scenario: Multiple saved sessions
- **WHEN** reload captures contain different starting counters
- **THEN** replay checks each transition and rejects a stale build on any reading

### Requirement: Replay the first dropdown open
Level 9 SHALL start stock dropdown lists hidden and exclude census placeholders from child traversal.

#### Scenario: Initialize and open a menu
- **WHEN** an addon initializes a fresh dropdown, opens it and closes it
- **THEN** the list emits OnShow followed by OnHide with no prior hide

#### Scenario: Enumerate the dropdown template
- **WHEN** an addon enumerates direct children on a fresh UIDropDownMenuTemplate
- **THEN** only its button appears

### Requirement: Preserve slider orientation through XML inheritance
Level 9 SHALL apply slider orientation from inherited and inline XML while preserving the plain slider default.

#### Scenario: Use a standard options slider
- **WHEN** an addon creates a slider using OptionsSliderTemplate
- **THEN** the orientation is horizontal and the thumb is in the overlay layer

#### Scenario: Override an inherited orientation
- **WHEN** a slider declares vertical orientation over a horizontal template
- **THEN** its orientation is vertical

### Requirement: Use client-specific item button definitions
Level 9 SHALL build intrinsic item buttons from the matching client XML and respect measured template availability.

#### Scenario: Create an intrinsic item button
- **WHEN** an addon creates an ItemButton
- **THEN** the regions follow the pinned order and layers, with a mask only on Forever

#### Scenario: Request a Classic virtual template on Forever
- **WHEN** addon code requests ItemButtonTemplate on Forever and no addon defines it
- **THEN** CreateFrame raises the recorded missing inherited node error

### Requirement: Preserve partial layout application
Level 9 SHALL expose client-specific nine-slice layout data and preserve errors and partial results observed in W10.

#### Scenario: Apply Dialog
- **WHEN** an addon applies Dialog to a fresh frame
- **THEN** it receives eight textures without a center or child frame

#### Scenario: Apply unique corners without a kit
- **WHEN** an addon applies UniqueCornersLayout to a fresh frame without a texture kit
- **THEN** the call raises a formatting error after creating the top left corner

### Requirement: Level 9 character and frame isolation
The simulator SHALL distinguish pet spellbook slots, frame depth and actual state transitions on both clients.

#### Scenario: Pet spellbook lookup
- **WHEN** only a player spell or pet action exists at a pet book index
- **THEN** the pet book lookup returns nil

#### Scenario: Frame hierarchy
- **WHEN** a frame queries its highest level
- **THEN** include itself and direct children, adding deeper descendants when requested

#### Scenario: Challenge activity
- **WHEN** an active challenge map appears or changes
- **THEN** emit a start with that map ID, skipping flag-only changes and clears

#### Scenario: Equipment changes
- **WHEN** a snapshot or cursor transfer changes an equipment slot
- **THEN** report the changed slot with its resulting empty flag

### Requirement: Candidate writer and counter validation
The public pilot gate SHALL require identified complete-run writers and integer verification counts.

#### Scenario: Unknown writer among known versions
- **WHEN** either client's completed runs include an unknown writer
- **THEN** refuse the public claim and preserve private diagnostics

#### Scenario: Non-integer count
- **WHEN** a boolean or floating-point value equals an expected scenario, failure or seed count
- **THEN** refuse the public claim

### Requirement: Level 9 observable state changes
The simulator SHALL apply client-specific timing and restrictions to character and collection reads.

#### Scenario: Synchronous setters
- **WHEN** toy setters or Forever color overrides emit updates
- **THEN** listeners observe committed values before the setter returns

#### Scenario: Restricted attack power
- **WHEN** a known attack power sample is read during stat restriction
- **THEN** Forever returns a secret value and Era returns the numeric value

#### Scenario: Successive player snapshots
- **WHEN** the first snapshot after initialization or reset has populated the resource listeners
- **THEN** later snapshots report health, maximum health, active power and level changes independently

### Requirement: Pinned two-client verification
The maintainer verifier SHALL support an explicit comparison with the local Era and Forever Blizzard UI sources and leave standalone verification isolated from local settings.

#### Scenario: Missing or invalid pin
- **WHEN** source verification is requested with either checkout missing, incomplete, modified or mismatched
- **THEN** fail before running addon tests without fetching a replacement

#### Scenario: Required provider absent
- **WHEN** a required scenario, offline block, clean control or isolated fault lacks providers on a selected client
- **THEN** withhold the pinned pass even if the standalone scenarios succeed

#### Scenario: Extracted toolkit
- **WHEN** CI runs the packaged pilot with both source trees
- **THEN** check both commit IDs and provider counts and retain the report separately from the standalone run
- **AND** leave all required live observations unresolved

### Requirement: Comparable release observations
The RowCheck candidate verifier SHALL require comparable calibration observations and matching standalone and pinned scenario outcomes before it emits a live claim.

#### Scenario: Source comparison fails
- **WHEN** the live comparison succeeds but an independent pinned offline run fails or lacks a matching client, plan or control
- **THEN** emit no public claim and keep private evidence out of the pinned command

#### Scenario: Missing calibration observations
- **WHEN** a frame parent capture lacks the required client relationships or no usable value template comes from the declared build
- **THEN** withhold calibration credit for that client

#### Scenario: Both comparisons pass
- **WHEN** both clients pass the independent comparisons against the same candidate
- **THEN** report the pinned commits, provider counts and defect counts separately from the live evidence summary

### Requirement: Stock combat audio settings
The level 9 harness SHALL preserve available Blizzard audio providers and callback metadata.

#### Scenario: Settings change
- **WHEN** a combat audio setting changes on either pinned client
- **THEN** its stock callback retains the registered refresh and preview behavior

#### Scenario: Custom pulse sounds
- **WHEN** a Forever addon substitutes a pulse sound in the public map or through the stock setter
- **THEN** the stock getter reads the substitution and the setter refreshes the active manager

### Requirement: Author-visible measurement provenance
The test command SHALL report attributed measurement counts by client, API, method and source-build status when auditing confidence. It SHALL offer an independent current-measurement gate.

#### Scenario: Stale or approximate answer
- **WHEN** an addon uses a nearest answer or a measurement without a matching build and the author requests current measurements
- **THEN** fail the gate and identify the client and API without including measurement inputs or return values

#### Scenario: No attributed answers
- **WHEN** a test uses only explicit mocks or no measured templates
- **THEN** the gate permits the run and reports no measurement credit

#### Scenario: Calls through helpers
- **WHEN** a recognized client helper uses a measurement with a visible addon caller
- **THEN** include that answer and exclude calls attributed to test code or runner setup

#### Scenario: Recorded sound mismatch
- **WHEN** an addon plays the checkbox kit on SFX then repeats it without a channel in the same frame with the first handle active
- **THEN** report PlaySound as a chosen default and withhold high confidence

### Requirement: RowCheck viewport and packaged inputs
The offline RowCheck scenario SHALL require a visible selected row within the vertical viewport on both clients. Toolkit verification SHALL compare the packaged pilot code, manifests, plan, tests and scenario requirements with the checkout before execution.

#### Scenario: Offset conceals a clipped row
- **WHEN** the offset is correct but the selected row extends below the viewport
- **THEN** the scenario fails before live comparison

#### Scenario: Packaged requirements omit an assertion
- **WHEN** one client loses a required check in the package
- **THEN** verification stops before running the pilot

### Requirement: Identify the failed scenario assertion
Scenario reports SHALL identify the required assertion whose diagnostic stopped the test when the runner can attribute it. Public scenario results SHALL omit raw assertion errors and undeclared labels.

#### Scenario: A nested comparison fails before a later check
- **WHEN** a required named table comparison fails before the final check
- **THEN** the scenario identifies the comparison label even though both checks are missing

#### Scenario: A caught failure precedes another error
- **WHEN** a hook catches an assertion and exits with a different error
- **THEN** the scenario does not attribute the failure to the caught assertion

### Requirement: Error message evidence for required checks
The runner SHALL withhold scenario credit when expected error text matches only a standard Lua source location or traceback. It SHALL preserve the original assertion return value.

#### Scenario: The filename contains the expected text
- **WHEN** a test in test_marker.lua expects marker and raises an unrelated error
- **THEN** the required label stays missing even though the legacy assertion succeeds

#### Scenario: A nested entry raises the expected error
- **WHEN** an entry fails and the expected text occurs in its actual error message
- **THEN** the required check receives credit

### Requirement: Preserve measured argument identity
The runner SHALL count a lossy template collision or ignored extra argument as nearest while preserving the legacy answer and source build.

#### Scenario: A comma joins the unit and power type
- **WHEN** an addon supplies the string player,1 instead of the token player and the number 1
- **THEN** the measurement gate rejects the approximate match on both clients

#### Scenario: The reset calculation ignores extra arguments
- **WHEN** the addon passes an extra argument to the measured daily reset query
- **THEN** its answer counts as nearest instead of derived

### Requirement: Measure named addon tail calls through client helpers
The measurement gate SHALL count recorded answers reached through a named addon namespace tail call to a model or stock helper when the caller can be identified.

#### Scenario: Addon returns a weekly reset query
- **WHEN** a named namespace function or method returns the weekly reset query directly
- **THEN** its underlying daily reset measurement contributes to the addon build counts

#### Scenario: Test calls the stock API directly
- **WHEN** a test calls the stock API directly and the addon has a field of the same name
- **THEN** the direct test call adds no measurement to the addon

### Requirement: Stock Forever aura group assignment
With the Forever group factories loaded, the custom aura container SHALL use Blizzard's group manager to assign frames to fixture auras. Without the factories it SHALL retain standalone assignment.

#### Scenario: An aura moves up after a removal
- **WHEN** two auras have frames and the first aura disappears
- **THEN** the remaining aura retains its frame and Blizzard's manager releases the other frame to the simulator pool

#### Scenario: Aura group code uses a private helper
- **WHEN** the pinned script resolves a public fixture instance ID
- **THEN** the public ID remains unchanged and the helper stays outside addon globals

### Requirement: Require selection-consistent evidence
Live verification SHALL reject a current result that contradicts its saved category, selected categories or step membership. The guide SHALL request export review before another run. Missing optional legacy fields SHALL remain supported.

#### Scenario: A completed step belongs to a disabled category
- **WHEN** a current run reports a pass but the saved selection excludes the step's category
- **THEN** the result cannot support a verified claim or a complete run writer

#### Scenario: An open result occurs twice in the saved order
- **WHEN** the same step ID appears twice in the order of an open run with passing assertions
- **THEN** the guide requests review and withholds the end command

### Requirement: Isolated table key probe
CTProbe SHALL never mark tables or generate secret keys for the manual table diagnostics. Historical key replay SHALL require complete matching readings and reject logs with forbidden CTProbe actions.

#### Scenario: A raw write differs
- **WHEN** an eligible marked table accepts a wrapped key for a raw write on only one side
- **THEN** comparison names the differing operation without exposing any key or error text

#### Scenario: Marking is unavailable
- **WHEN** a player invokes the old tablekeys command
- **THEN** the probe explains that the command is disabled and retains previous evidence

### Requirement: Separate bundled measurement inventory from addon usage
Verification SHALL report per-client template counts by source build status and API counts by completeness of current templates. The candidate gate SHALL verify those counts against the checkout separately from addon calls.

#### Scenario: One API has current and older answers
- **WHEN** only one of two recorded templates matches the census build
- **THEN** the API counts once under someCurrent and each template counts under its own status

#### Scenario: The pilot inventory is substituted
- **WHEN** a report supplies different counts or an unexpected inventory field
- **THEN** the candidate gate withholds the verified claim

### Requirement: Distinguish redacted returns from complete evidence
Measurement audits SHALL count a selected answer with any redacted value or placeholder GUID once as redacted and preserve its build and input match.

#### Scenario: Exact input with substituted text
- **WHEN** a measured return from the current build includes a privacy placeholder
- **THEN** ordinary tests keep the existing answer and the current measurement gate and offline verification reject it

#### Scenario: Nested redactions
- **WHEN** a returned table includes several redacted fields
- **THEN** the audit reports one affected call without exporting any field contents

### Requirement: Preserve level 9 widget identity
The simulator SHALL resolve level 9 widget names from creation state independently of addon fields.

#### Scenario: Anonymous row with a label
- **WHEN** an addon stores a font string in an anonymous row's name field
- **THEN** a button template can create its regions and expand $parent using the nearest named ancestor

#### Scenario: Global alias
- **WHEN** an addon sets a button's name field to a global alias
- **THEN** the original creation name still identifies the button for click lookup

### Requirement: Check Forever game rule evidence
The verifier SHALL check M4 against the matching Forever census and reject contradictions with measured game rule templates of that build.

#### Scenario: Incomplete capture
- **WHEN** the M4 rule set differs from the census or an invalid-ID control is absent
- **THEN** the bundle lacks required calibration evidence

#### Scenario: Contradictory active rule
- **WHEN** M4 records false but the same-build template for the same rule returns zero or true
- **THEN** the verifier reports a mismatch and withholds live verification

### Requirement: Attribute template initialization to the frame creator
The confidence report SHALL exclude synchronous template initialization gaps from a direct test fixture call and retain those gaps for addon-owned frame construction.

#### Scenario: Fixture creates a tooltip
- **WHEN** a test inside the addon or in an external test folder creates a tooltip directly
- **THEN** the standalone fixture's template setup alone cannot lower addon confidence

#### Scenario: Addon constructs a tooltip
- **WHEN** the test calls a named addon helper that creates or tail-returns a tooltip
- **THEN** missing initialization providers remain visible in the confidence report

### Requirement: Shared recordings for addon test workers

The addon test runner SHALL share the relevant bundled recording groups across workers for each requested client without changing build checks or test results.

#### Scenario: Multiple test files target both clients
- **WHEN** an addon has two test files that read a recorded item on Era and Forever
- **THEN** workers for each client share one temporary projection and return the same results as the full recording bundle
- **AND** seeded clean controls continue to read the full bundle

### Requirement: Client refresh regression checks

The harness SHALL keep the hook manifest aligned with the bundled client builds and preserve earlier offline levels. Historical calibration SHALL supply the original scene conditions without adding optional panels to the current census.

#### Scenario: Signatures remain unchanged across builds
- **WHEN** a refreshed client declares the same prohibited hooks
- **THEN** the manifest identifies the new build and level 9 rejects those hooks

#### Scenario: Replay optional or archived scenes
- **WHEN** a test needs a load-on-demand panel or a historical scene outside focused play
- **THEN** the test supplies the missing setup locally and still checks the results
- **AND** later tests see the original client surface

### Requirement: XML slider value bounds

Level 9 SHALL apply numeric slider minimum and maximum attributes from templates and inline elements before attachment. An omitted bound SHALL retain the inherited value.

#### Scenario: A derived slider changes only the minimum
- **WHEN** a slider inherits a range from -1 to 50 and sets its minimum to 0
- **THEN** its range is 0 to 50

#### Scenario: A stock speaker slider attaches
- **WHEN** the voice template declares bounds of 0 and 100 and the fixture has output volume 36
- **THEN** the attached slider reads 36 and displays 36 percent

### Requirement: Demand-loaded player choice frame

Level 9 SHALL create the hidden Forever player choice frame only on successful demand load. The coverage probe SHALL label the load condition.

#### Scenario: Stock UI load
- **WHEN** the Forever player choice addon loads for the first time
- **THEN** the hidden frame exists before ADDON_LOADED and uses the pinned mixin when available
- **AND** a repeated load preserves the same frame

#### Scenario: Unavailable panel
- **WHEN** the addon is disabled or absent
- **THEN** a load attempt leaves the frame absent

### Requirement: Empty slot result counts

At level 9 the harness SHALL preserve the difference between no return values and a single nil for measured empty inventory slots.

#### Scenario: Empty player equipment
- **WHEN** an addon requests the link of an empty worn player slot
- **THEN** GetInventoryItemLink returns zero results

#### Scenario: Empty bag slot
- **WHEN** an addon requests the ID or item info of an empty bag slot through C_Container
- **THEN** each function returns zero results
- **AND** after placing an item there each function returns its populated answer

### Requirement: Preserve observed result counts for absent data
The level 9 runner SHALL distinguish a measured absence of results from a single nil or an empty collection for supported queries. Exact negative samples SHALL NOT override configured atlas data.

#### Scenario: No map group
- **WHEN** an addon asks for the group of a map without a group
- **THEN** the query returns zero results

#### Scenario: A fixture supplies an atlas absent from the recording
- **WHEN** an addon reads an atlas configured by the test under a name that previously returned no results
- **THEN** the query returns the configured atlas

#### Scenario: An empty totem slot contains an interior nil
- **WHEN** an addon queries an empty first totem slot on either client
- **THEN** it receives seven results with a nil icon and two trailing zeroes

### Requirement: Keep client-specific result positions for populated queries
The level 9 runner SHALL preserve client-specific field positions and trailing nils for modeled profession, specialization, talent, quest, spell and battlefield queries.

#### Scenario: Profession position differs from skill index
- **WHEN** a populated Forever profession list has primary indices six and seven
- **THEN** the first two of seven results identify those rows and the information query uses the returned indices

#### Scenario: Era quest ID is hidden
- **WHEN** an Era quest has an ID and the display flag is false
- **THEN** the eighth result contains the ID and the tenth result is false

#### Scenario: Specialization changed
- **WHEN** a character changes class or the test supplies a different talent tree
- **THEN** recorded role and primary stat values for an unrelated specialization do not follow the change

### Requirement: Preserve explicitly empty fields on character queries
At level 9 the runner SHALL preserve the measured nil fields for missing units, auras, ranges, items, spells, forms, map positions and quest objectives. It SHALL retain an explicit false range result.

#### Scenario: Absent focus
- **WHEN** an addon counts the results of UnitGUID for a missing focus
- **THEN** it receives one nil

#### Scenario: Absent objective
- **WHEN** an addon asks GetQuestLogLeaderBoard for a missing objective
- **THEN** it receives three nils

#### Scenario: Known target outside range
- **WHEN** a fixture explicitly marks the target out of range
- **THEN** the item and spell range queries return false

#### Scenario: Absent unit position
- **WHEN** an addon queries UnitPosition for an absent focus
- **THEN** Era returns four nils and Forever returns three nils followed by zero

### Requirement: Compare idle answers field by field
The level 9 candidate replay SHALL check recorded fields for empty weapon enchant slots, idle arena status, unit server and battle pet queries, file ID checks and item eligibility with matching pet presence on both clients.

#### Scenario: Enchant slot missing between populated slots
- **WHEN** an addon checks the twelve weapon enchant fields with an empty off hand
- **THEN** fields five through eight are false followed by three nils and later fields keep their positions

#### Scenario: Equipment eligibility uses instant item metadata
- **WHEN** the active item provider supplies a weapon slot for one item and a non-equipment token for another
- **THEN** the first item is equippable and the second is not

#### Scenario: No focus
- **WHEN** no focus exists
- **THEN** the same-server query returns true and the battle pet level query returns one nil

### Requirement: Share stock input resolution
The level 9 runner SHALL retain the loaded Blizzard binding lookup and use the existing key command fallback when stock code is absent.

#### Scenario: Modified key with an override
- **WHEN** an addon queries a keyboard input with Shift and Meta held
- **THEN** the active override takes priority and clearing it restores the stored command

### Requirement: Distinguish missing and disabled settings
Level 9 SHALL keep unknown boolean settings distinct from disabled settings and use recorded unavailable expansion caps when no explicit cap exists.

#### Scenario: Missing CVar
- **WHEN** a boolean query reads an unknown setting
- **THEN** both the public and namespaced functions return one nil

#### Scenario: Unavailable expansion
- **WHEN** the addon queries expansion index 1 or 2 without a cap entry
- **THEN** the result is zero

### Requirement: Action slot queries preserve native field positions and timer types

Level 9 SHALL preserve the observed idle cooldown flags and the result positions read by both pinned action bars.

#### Scenario: A carried item leaves inventory
- **WHEN** the last copy leaves and no explicit timer exists
- **THEN** the container cooldown flag is numeric zero and the Forever item cooldown flag is boolean false

#### Scenario: A pet command and a stance are configured
- **WHEN** an addon reads the pet command and stance
- **THEN** pet range flags occupy positions eight and nine and the stance spell ID occupies position four

### Requirement: Offline snapshot decoding preserves the game codec

The offline snapshot scanner SHALL preserve decoded values, error outcomes and error positions when it accelerates input scanning.

#### Scenario: Brackets and escaped delimiters in strings
- **WHEN** a snapshot string contains a bracket, escaped quote or backslash
- **THEN** the harness returns the same string as the game codec

#### Scenario: Invalid whitespace
- **WHEN** a JSON array contains vertical tab outside a string
- **THEN** both paths reject it at the same position

### Requirement: Unknown frame templates limit addon confidence

Level 9 SHALL record missing addon-requested frame templates in chosen defaults and cap the affected client's confidence at PARTIAL.

#### Scenario: Test fixture uses a missing template before the addon
- **WHEN** test setup and later addon code both request the same unknown template
- **THEN** the addon use lowers confidence even if the warning was already recorded

#### Scenario: Missing parent in a virtual definition
- **WHEN** an addon instantiates an XML template that inherits an unknown parent
- **THEN** confidence includes that parent and excludes unused virtual definitions

### Requirement: Preserve card instructions in verification guides

The guide SHALL retain each selected card's command lines and instructions for collecting and saving its result.

#### Scenario: A command contains multiple lines
- **WHEN** a selected card supplies a multiline command
- **THEN** the guide preserves command order, line boundaries and argument spacing

#### Scenario: A player resumes an unfinished check
- **WHEN** the pending card requires cleanup after its result
- **THEN** the guide includes that cleanup without asking for a new import

### Requirement: Check release card evidence before replay

Addon verification SHALL identify every expanded step without a required assertion before running replay or issuing a player handoff.

#### Scenario: Visual check has only diagnostics
- **WHEN** a visual check has a player verdict and only diagnostic assertions
- **THEN** verification names the step before replay and ordinary plan validation still accepts the card

### Requirement: Expose scenario coverage and confidence separately in JUnit

JUnit output SHALL include suite properties for required scenario statuses and audited confidence levels per client without adding tests.

#### Scenario: Both clients verify the same scenario
- **WHEN** a required scenario passes for Era and Forever
- **THEN** each client has its own scenario status and its own confidence property

### Requirement: Spell membership and aura classification
Level 9 SHALL keep player and pet membership separate and honor explicit spell aura secrecy levels before client defaults.

#### Scenario: Pet membership with overrides
- **WHEN** an addon checks a pet spell with overrides enabled
- **THEN** only the pet spellbook supplies membership for the base and replacement IDs

#### Scenario: Idle spell aura classification
- **WHEN** no secrecy fixture applies
- **THEN** the aura classification defaults to NeverSecret on Era and ContextuallySecret on Forever without enabling restrictions

### Requirement: Player spell flags
Level 9 SHALL use explicit player spell flags for spell usability, passive, helpful and harmful queries and preserve the argument count on recorded fallback.

#### Scenario: Insufficient power
- **WHEN** a previously usable spell gains the noMana flag
- **THEN** a SPELL_UPDATE_USABLE handler reads false and true from C_Spell.IsSpellUsable

#### Scenario: Recorded lookup
- **WHEN** no harmful flag applies and the caller passes only a spell identifier
- **THEN** the recording lookup receives that single argument

### Requirement: Consistent spell identifiers
Level 9 SHALL resolve the same player spell by its ID, unique name and generated spell link for metadata, flag, cooldown and power cost queries.

#### Scenario: Fixture changes
- **WHEN** a character spellbook replaces a harvested spell's name and icon
- **THEN** the new link resolves to the configured spell and removing the book restores the harvested metadata

#### Scenario: Empty power cost
- **WHEN** a fixture supplies an empty list of costs for a spell with a recorded cost
- **THEN** a power cost query returns the empty list for each identifier

### Requirement: Table integrity during forced verification
Forced level 9 verification SHALL fail a test if a retained frozen table changed or a table marked DisallowSecretKeys retains a secret key at a load boundary.

#### Scenario: Frozen write before reload
- **WHEN** a test changes an existing frozen field and reloads without calling the clean check
- **THEN** verification fails even if the test opted out of handled errors

#### Scenario: Secret key at exit
- **WHEN** a marked table retains a secret key at test completion
- **THEN** verification reports the violation without including the key or value

### Requirement: Blocked actions in verified addon tests
Level 9 forced verification SHALL reject recorded blocked actions even when the client did not raise a Lua error.

#### Scenario: Blocked edit followed by reload
- **WHEN** an addon attempts a blocked macro edit during combat and the test reloads
- **THEN** forced verification fails with the blocked action name

#### Scenario: Ordinary test result
- **WHEN** a passing addon test leaves a blocked action or retained table violation
- **THEN** the ordinary report preserves its result, identifies the test in a warning and sets client confidence to LOW

### Requirement: Completed assertion attempts
A required scenario SHALL receive credit for a label only when all started assertions with that label complete successfully.

#### Scenario: Metamethod throws during comparison
- **WHEN** a test catches an error from a comparison or message formatter and repeats the label successfully after reload
- **THEN** the required label remains missing and the passing test has an unverified scenario

#### Scenario: Nested success
- **WHEN** nested assertions with one required label both succeed
- **THEN** the label receives credit

### Requirement: Forced checks for plan blocks
Verification SHALL apply the same forced error and state checks to a level 9 offline plan block as to named addon tests.

#### Scenario: Silent violation before reload
- **WHEN** a verified plan block leaves a frozen table changed, triggers a blocked action or consumes a secure callback error before reload
- **THEN** verification records a failure and LOW confidence without publishing the private callback message

### Requirement: Injected event payload confidence
Level 9 SHALL report an assumed payload in chosenDefaults when the addon receives an injected event with registration-only evidence or a conflicting known Lua field type.

#### Scenario: Explicit injection with an undocumented payload
- **WHEN** an addon handles a required injected event successfully on a client with only registration evidence
- **THEN** the listener may earn delivery credit while confidence is at most PARTIAL

#### Scenario: Test-only listener
- **WHEN** only test code receives the injected event
- **THEN** the injection does not reduce addon confidence

### Requirement: Event field aliases
The simulator audit and level 9 addon injection checks SHALL validate UnitTokenVariant as a string and UnitCastBarID, VoiceChatID, time_t, WOWMONEY and fileID as numbers when present.

#### Scenario: Numeric token on a power event
- **WHEN** an addon receives UNIT_POWER_UPDATE with a numeric unit token
- **THEN** the simulator audit flags the first field for a simulator callback and the injection check limits confidence for a test injection

#### Scenario: Optional cast bar
- **WHEN** an otherwise valid spellcast event carries nil in an optional cast bar field
- **THEN** the field passes both type checks

### Requirement: Event input evidence limits
Level 9 SHALL limit confidence when an addon receives an injected field with unknown type or a missing required GUID. Optional nils SHALL remain valid.

#### Scenario: Missing initiator
- **WHEN** a listener accepts an injected countdown cancellation with a nil required initiator
- **THEN** the event remains delivered and its payload appears in chosenDefaults

#### Scenario: Spell range identifiers
- **WHEN** a spell range update carries a name or numeric ID
- **THEN** the audit and injection check accept either type and flag a boolean identifier

#### Scenario: Nameplate unit tokens
- **WHEN** a nameplate unit event supplies an enum number instead of a unit string
- **THEN** the audit and injection check flag the unit field

### Requirement: Simulator listener argument evidence
Level 9 SHALL apply the same catalog type checks to simulator callbacks and injected events. It SHALL report unsupported simulator argument counts in chosenDefaults for addon listeners.

#### Scenario: Initial soft interaction
- **WHEN** the addon accepts a simulated target acquisition with nil for a required previous GUID
- **THEN** a matching simulator sequence receives delivery credit and the client and scenario reports flag the event payload

#### Scenario: Missing simulator field
- **WHEN** a simulator callback omits the required bag index and the addon ignores the index
- **THEN** the callback runs and chosenDefaults includes eventPayloads.BAG_UPDATE

### Requirement: Frozen plain table additions
Level 9 SHALL reject an ordinary write to an absent key of a frozen table that originally had no metatable. It SHALL preserve the original object, its public metatable result and raw reads.

#### Scenario: Short-lived addition
- **WHEN** addon code attempts to add a new key and then remove it before a state check
- **THEN** the first write raises and the key remains absent

#### Scenario: Harness restoration
- **WHEN** test code retains the original plain table after the simulated client is removed
- **THEN** the temporary guard no longer affects the table

### Requirement: Client table ownership at freeze
Level 9 SHALL reject freezing the client global environment, shared Lua libraries, API namespaces, Enum, Constants and their direct groups through addon calls. It SHALL use object identity to distinguish addon replacements.

#### Scenario: An addon attempts to freeze the global environment
- **WHEN** the addon catches the failed freeze attempt and reloads
- **THEN** the global environment remains mutable and the next test runs with its normal hidden globals

#### Scenario: Namespace replacement
- **WHEN** addon code holds the original client namespace and replaces the global with an addon table
- **THEN** a freeze attempt on the original fails and the addon can freeze its own table

### Requirement: Attribute wrapped event listeners
At level 9 the runner SHALL attribute event arguments and sequence evidence to addon callbacks reached through a registered secure wrapper.

#### Scenario: Nested listener wrappers
- **WHEN** an addon original or post-hook receives an event through nested secure wrappers
- **THEN** the runner audits the payload and credits the event once on successful dispatch

#### Scenario: Unreached hook or unrelated helper
- **WHEN** a test listener throws before an addon post-hook or calls an unrelated wrapped helper
- **THEN** neither the skipped hook nor the helper counts as an addon listener

### Requirement: Resume filtered aura slot batches
Level 9 SHALL preserve filtered slot order across pages of a stable aura fixture and isolate returned points from later queries.

#### Scenario: Multiple batches
- **WHEN** more matches exist than a positive batch size permits
- **THEN** the first result resumes the query at the next match
- **AND** the last page starts with nil even when its batch is full

#### Scenario: Mutable points
- **WHEN** an addon changes a returned points list
- **THEN** a fresh lookup reads the original fixture values

### Requirement: Filter Forever player spellbook searches
Level 9 SHALL honor the four Forever spellbook search options and prefer an eligible active match.

#### Scenario: Hidden, future and inactive rows
- **WHEN** a search omits the corresponding inclusion flag
- **THEN** those rows are excluded and a miss returns no values

#### Scenario: Spell inside a flyout
- **WHEN** a requested spell belongs to an eligible flyout and flyouts are included
- **THEN** the search can return its player slot and the slot metadata identifies the flyout

### Requirement: Preserve evidence through saved addon functions
Level 9 SHALL count calls through a named local or captured addon function when LuaJIT retains the binding but removes the addon frame.

#### Scenario: Local alias returns an unsupported API answer
- **WHEN** a test calls an addon helper through a local variable and the helper directly returns an unmodeled query
- **THEN** the query limits confidence on the affected client

#### Scenario: Captured addon function calls a measured helper
- **WHEN** a test callback invokes a captured addon function returning a measured helper answer
- **THEN** its underlying measurement is attributed once

#### Scenario: A test shadows an addon alias
- **WHEN** an inner local with the same name holds a game API directly
- **THEN** the test call does not count as addon evidence

### Requirement: Preserve evidence through protected test calls
Level 9 SHALL attribute an addon query when a test callback directly uses pcall on an addon function that tail-calls the query.

#### Scenario: Protected addon call
- **WHEN** a test passes an addon function to pcall and it directly returns an unsupported or measured answer
- **THEN** the recorder includes the answer once and preserves the protected call results

#### Scenario: Protected test setup
- **WHEN** the test passes a client API directly to pcall
- **THEN** the call contributes no addon evidence

### Requirement: Protect shared widget tables from addon freeze calls
Level 9 SHALL reject freezing preexisting client frames and shared widget metatables and method tables by identity.

#### Scenario: An addon creates the first widget of a type
- **WHEN** the addon attempts to freeze the resulting shared metatable or method table
- **THEN** the operation fails and the shared table stays unfrozen

#### Scenario: An addon copies methods
- **WHEN** the addon copies methods into a new local table
- **THEN** the addon can freeze its own copy

### Requirement: Trace legacy Forever PvP talent batches
Level 9 SHALL record ordered LearnPvpTalents requests only for Forever with an explicit legacy action fixture. Calls SHALL limit confidence.

#### Scenario: Record a batch
- **WHEN** an addon passes a nonempty sequence of positive integer talent IDs
- **THEN** the fixture records those IDs in order without applying a selection, spending points or emitting talent events

#### Scenario: Invalid sequence
- **WHEN** a batch contains an absent or invalid ID
- **THEN** the entire call remains unsupported and records no request

### Requirement: Measure frozen writes on scratch tables
CTProbe SHALL offer a manual out-of-combat comparison of direct writes, raw writes and metatable replacement on separate probe-owned frozen tables. It SHALL preserve saved readings on reload and compare only complete results for the exact client build.

#### Scenario: A write raises
- **WHEN** the client rejects a write to a frozen table
- **THEN** the probe records failure separately from observed table changes and continues with the other operations

#### Scenario: Combat
- **WHEN** the player requests the comparison in combat
- **THEN** the probe leaves previous observations untouched

### Requirement: Reject writes to existing frozen fields in addon Lua
Level 9 SHALL guard field and index assignment targets in addon Lua files of TOCs mentioning freeze. The guard SHALL retain table identity, preserve reads and defer the error until the write. It SHALL leave lower levels unchanged.

#### Scenario: Replace or delete a frozen entry
- **WHEN** a guarded assignment targets a previously frozen entry through a local alias or a nested field
- **THEN** the write raises without mutation and a protected caller can observe the error

#### Scenario: An addon delegates new fields
- **WHEN** a guarded write targets a missing field with an existing __newindex table
- **THEN** the assignment can reach the delegate without changing any frozen field

#### Scenario: The same source loads on another client
- **WHEN** the runner reuses compiled source on reload
- **THEN** guarded writes use the active client registry

#### Scenario: Report restriction limits
- **WHEN** an addon uses a partial freeze or secret key guard or calls the unsupported dynamic hook restriction
- **THEN** the test and verification tools warn about that limit for the affected client and keep confidence below HIGH
- **AND** the dynamic hook restriction remains a strict failure

### Requirement: Trace unresolved callers by client
A maintainer SHALL be able to trace level 9 tests against the matching pinned source and static inventory. A trace SHALL preserve test outcomes and omit arguments, stacks and absolute paths.

#### Scenario: Classify a gap hit
- **WHEN** a filtered name runs during a load, call or event
- **THEN** retain its first observed owner and relative source location when available for that phase on that build
- **AND** keep registration, injection, tests, dependencies and unknown callers separate from addon and stock executions

#### Scenario: Detect the aura map restriction
- **WHEN** an addon uses the Forever stock aura group and the frame map calls the partial table security provider
- **THEN** include that default in addon confidence even when tracing is off
- **AND** a test-only creation does not lower addon confidence

#### Scenario: Reject mismatched evidence
- **WHEN** the evidence disagrees with the build or the inventory, or selected tests fail or are missing
- **THEN** the maintainer command fails without publishing a successful trace

### Requirement: Preserve the source of table and protected test callbacks

Level 9 SHALL attribute a tail-returned client query to the addon when a test calls its function through an indexed table, a field alias, pcall or xpcall. The optional runtime gap trace SHALL use the recovered addon source for these calls and for captured addon callbacks.

#### Scenario: Addon callback returns an unsupported answer

- **WHEN** a test calls an addon callback from a table or through a protected call and the callback directly returns an unsupported API result
- **THEN** the answer limits confidence, and tracing identifies the addon without exposing its arguments

#### Scenario: Test setup uses the same field name

- **WHEN** a test table holds a client query at a key also present on the addon namespace
- **THEN** the test call does not lower addon confidence or count as an addon hit

### Requirement: Attribute indirect execution of unresolved calls

Level 9 SHALL retain the addon origin of calls through secure execution, frame handlers and their hooks. The optional trace SHALL retain the timer callback origin through a tail call and distinguish a direct native timer registration from an addon callback definition.

#### Scenario: Secure calls from tests and addons
- **WHEN** setup and an addon independently invoke an unsupported game API through secure execution
- **THEN** only the addon call limits addon confidence and each trace identifies its caller

#### Scenario: Shared native frame script
- **WHEN** test code and an addon register the same game function as a script or hook on separate slots
- **THEN** the trace reports the owner of the executed registration and preserves GetScript identity

#### Scenario: Timer callbacks
- **WHEN** timers are cancelled or two callers schedule the same native function
- **THEN** the trace reports only executed entries and keeps separate callers without inventing a native definition line

### Requirement: Report fixture calls in gap traces

The trace SHALL distinguish matched mock answers, unmatched mock calls and actual provider calls to the same name on one client. It SHALL omit argument and return values.

#### Scenario: Only a mock ran
- **WHEN** a tracked call uses an author fixture
- **THEN** the trace records the match result and keeps the provider in the missed list until a qualifying execution

### Requirement: Track actual registry deliveries

Level 9 SHALL attribute a delivered event to executed addon callbacks behind the frame event registry, including callbacks with bound arguments.

#### Scenario: Unverified registry payload
- **WHEN** a test injects an event without a documented contract and the registered addon callback handles it
- **THEN** the event limits confidence and an enabled trace identifies the addon callback

#### Scenario: Local registry notification
- **WHEN** code calls TriggerEvent directly
- **THEN** the registry still runs its callbacks without earning game event credit

### Requirement: Show role checks for scoped finder queries

The public level 9 GetLFGMode SHALL expose a role check by category and, for a specified raid finder slot, by matching ID. It SHALL use the pinned mode implementation when available, preserving the established explicit queue overrides.

#### Scenario: Role check between queue states
- **WHEN** a role check overlaps a queue fixture for the same category
- **THEN** a matching proposal or active queue takes precedence, and the role check precedes suspended or listed status

### Requirement: Demand-loaded player choice method inventory

Level 9 SHALL expose Forever player choice methods only after the panel loads, prefer pinned implementations and distinguish declarations from behavior in the standalone comparison.

#### Scenario: Panel loads
- **WHEN** Blizzard_PlayerChoice loads on Forever
- **THEN** the reviewed mixin and popup callbacks exist before ADDON_LOADED
- **AND** coverage checks each method and reports unimplemented callbacks as stubs

#### Scenario: Panel unavailable
- **WHEN** the panel is absent or a load fails
- **THEN** the load publishes no method declarations

### Requirement: Deliver ordinary resize handlers
The level 9 harness SHALL deliver OnSizeChanged to ordinary registered handlers on explicit size changes while preserving intrinsic script delivery. Rendered controls SHALL use the resulting dimensions.

#### Scenario: Child follows host
- **WHEN** a handler sets a child to its parent's new width
- **THEN** the child shrinks and an adjacent control can receive input in the new space

#### Scenario: Reapplying the same size
- **WHEN** a handler or caller reapplies the existing dimensions
- **THEN** the operation does not dispatch another resize callback

### Requirement: Report resolved dimensions before rendering
At level 9 the size queries SHALL reflect bounds from all-points anchors, including nested children, with or without a capture.

#### Scenario: Parent dimensions change
- **WHEN** a sized parent is resized before an anchored child lays out its contents
- **THEN** width, height and combined size reflect the resolved rectangle through every anchored level

#### Scenario: Remove anchors
- **WHEN** a frame clears the anchors that supplied its extents
- **THEN** subsequent size reads do not use the old inherited bounds

#### Scenario: Resize an initialized linear list
- **WHEN** a level 9 addon initializes a stock scroll box with a linear view and changes its size
- **THEN** the view reports a linear layout and the box delivers one callback with the new dimensions
- **AND** the pinned Blizzard UI handles the resize without a source error on either client

### Requirement: Read and write saved variables files
At level 9 `ct test` SHALL start a test from a saved variables file, simulate a quit and a crash, and give the text of the last save. It SHALL read a file as data only and SHALL NOT write to disk.

#### Scenario: Start from a file
- **WHEN** a test names a file in `savedVariablesFile`
- **THEN** the addon loads with the values in that file

#### Scenario: Quit
- **WHEN** a test calls `ctx.quit()`
- **THEN** the logout events fire with a closing client, the variables are saved and the next login is a first login

#### Scenario: Crash
- **WHEN** a test changes a saved variable and calls `ctx.crash()`
- **THEN** no logout event fires and the next login has the values of the last save

#### Scenario: Damaged or hostile file
- **WHEN** the file is cut short or holds code
- **THEN** the test file fails with the line and the reason, and no text from the file runs

#### Scenario: Numbers
- **WHEN** a saved number needs more than 16 significant digits
- **THEN** the next load has the number rounded to 16 digits
