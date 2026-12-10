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
`ct.py offline <plan>` SHALL run the plan's offline block in the runner, resolving `toc` inside the folder given by `--addons` (default: the folder above the CheckThat checkout) and refusing a `toc` that leaves it. When the TOC file of `offline.toc` (or of `offline.tocs.<client>` with `--client`) is not there, it SHALL exit 2 before the runner starts and name the key, the path and the `--addons` folder. It SHALL print JUnit with one case for each step, exit 1 when a step fails, and exit 2 when the plan has no block, is not valid or the run cannot start.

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

### Requirement: Only listed APIs can be mocked
The runner SHALL hold a closed list of mockable API names, and below offline level 5 a mock SHALL name a function on that list. At level 5 and up a mock MAY also name any function the client's surface lists, except Lua's own functions (the base library, the `string`, `table`, `math`, `bit`, `coroutine`, `os`, `io`, `debug` and `jit` tables, and the game's aliases of them such as `strsub`) and the functions the fake client's security, combat and timer model rests on (`CreateFrame`, `hooksecurefunc`, `issecurevariable`, `issecure`, `securecall`, `securecallfunction`, `secureexecuterange`, `forceinsecure`, `InCombatLockdown`, `RunScript`, `seterrorhandler`, `geterrorhandler` and `C_Timer`). Any other mock SHALL stop the run before the addon loads and fail with the name and "is not on the allow list". A plan cannot add to either rule.

#### Scenario: Unlisted mock
- **WHEN** a plan mocks `loadstring`, at any level
- **THEN** the run fails before any addon file loads and nothing is replaced

#### Scenario: A surface function at level 5
- **WHEN** a level 5 block on an Era TOC mocks `GetSpellInfo`, which the closed list does not name, and the same mock runs at level 4
- **THEN** the level 5 run calls the mock, and the level 4 run fails with "mock GetSpellInfo is not on the allow list"

#### Scenario: The fake client's model
- **WHEN** a level 5 block mocks `InCombatLockdown`, `hooksecurefunc` or `C_Timer.After`
- **THEN** the run fails before load with "is not on the allow list"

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

### Requirement: Runner scans addon files for Lua 5.1 differences
Before any addon file runs, the runner SHALL scan every file the TOC loads, XML and libraries included, with `tools/lua51_check.lua`. A finding SHALL fail the load step with the text `file:line: message` and no addon file SHALL run, except a warning. The scanner SHALL report `goto` used as a statement, `::name::` labels, the `\x`, `\z` and `\u{` escapes in short strings, any other escape Lua 5.1 does not know (such as `\M`) and, for the whole numeral, the `LL`, `ULL` and `i` number suffixes, hex numbers with a fraction or `p` exponent, `0b` binary numbers and `_` inside a number, and a `[[` nested inside a level-0 long string or comment, each with its own message. The escape findings SHALL be warnings: the game reads such an escape as the plain letter and loads the file. The runner SHALL load a file with a warning from the text Lua 5.1 reads (each such backslash dropped, lines unchanged), and SHALL put the warnings in its result as `warnings`. It SHALL count `\r\n`, `\n\r` and a lone `\r` as one line end, so a `--` comment ends at any of them. It SHALL skip comments and long strings, and SHALL accept `goto` used as a name, including after `=`, `,`, `(`, `return` or an operator.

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
After its summary, `ct.py offline` SHALL print the report of nil reads to stderr and put the same text in suite-level JUnit `<system-out>`, with `interface` and, when known, `build` in `<properties>`. It SHALL read census manifests from `tests/manifests/*.json`. Manifests SHALL be filtered by the run's interface first; `--build` then picks among those, and a `--build` that matches none exits 2 with a message. The report SHALL return the selected build even when no name was read as nil. With one manifest for the interface, or one picked with `--build`, it SHALL list the names present in that census, the names that addon code had set in that census session (`insecure`), and the names absent from it. With no manifest it SHALL list the names sorted. With several builds for the interface and no `--build`, it SHALL print "Interface N matches multiple builds. Showing unclassified names." and list the names unclassified. The report SHALL NOT change counts or exit codes.

#### Scenario: No manifest
- **WHEN** no manifest matches the interface
- **THEN** one sorted list of names is printed

#### Scenario: One manifest
- **WHEN** one manifest has the run's interface
- **THEN** the names are split into present and absent for its build, and JUnit properties name the build

#### Scenario: Several builds
- **WHEN** two manifests have the run's interface and `--build` is not given
- **THEN** the multiple-builds message is printed and `--build` with one of them selects it

### Requirement: Make check scans CheckThat for Lua 5.1 differences and banned globals
`make check` SHALL run the scanner over every file the CheckThat TOC files load, libraries included, and SHALL fail when CheckThat code outside `Libs` reads `io`, `os`, `jit`, `ffi`, `require`, `package`, `loadfile` or `dofile` as a global.

#### Scenario: Banned global in addon code
- **WHEN** a CheckThat file reads `io` as a global
- **THEN** `make check` fails and names the file and the global

### Requirement: Level 3 loads the addon as the game does
At level 3 the runner SHALL read the names on the TOC's `## SavedVariables` and `## SavedVariablesPerCharacter` lines and set each to nil before the files run. After the last file it SHALL assign each name that `savedVariables` holds, and leave the others as the files set them. With `## LoadSavedVariablesFirst: 1` it SHALL assign them before the first file. A `savedVariables` name the TOC does not declare SHALL fail the load step. It SHALL then fire ADDON_LOADED with the addon's folder name and whether the folder holds `Bindings.xml`, PLAYER_LOGIN, and PLAYER_ENTERING_WORLD with `true, false`, at each frame that registered the event. An event that no frame registered SHALL NOT fail the run. A handler that throws SHALL fail the load step with the event's name. `IsLoggedIn()` SHALL return false until PLAYER_LOGIN fires.

#### Scenario: File-scope write is lost
- **WHEN** an addon sets its saved variable at file scope and `savedVariables` holds a value for it
- **THEN** an entry called after load returns the saved value, not the file-scope value

#### Scenario: First login keeps the default
- **WHEN** `savedVariables` holds no value for a declared name
- **THEN** the value the file set is kept

#### Scenario: Login order
- **WHEN** an addon records the events it receives and `IsLoggedIn()` at each
- **THEN** it saw ADDON_LOADED with its folder name and `false` (no `Bindings.xml`) and `IsLoggedIn()` false, then PLAYER_LOGIN, then PLAYER_ENTERING_WORLD with `true, false`

### Requirement: Reload step loads the addon fresh
A `reload` step SHALL fire PLAYER_LEAVING_WORLD, PLAYER_LOGOUT and ADDONS_UNLOADING with `false` (the client is not closing), then copy each declared saved variable as the game saves it: strings, numbers, booleans and tables with string, number or boolean keys, without functions, userdata, threads or metatables. Two references to one table SHALL come back as two tables, and a reference to a table that holds it SHALL be dropped. A nil name SHALL not be written. The runner SHALL then load the addon fresh: globals the addon set, its frames, its registered entries and its upvalues SHALL be gone. It SHALL assign the copies and fire the login events with PLAYER_ENTERING_WORLD `false, true`. Mocks SHALL be set again, and their counts SHALL go on.

#### Scenario: State survives only in saved variables
- **WHEN** an entry sets a saved variable and a local upvalue, and a reload step follows
- **THEN** a later call sees the saved value and the upvalue's first value

#### Scenario: Logout write is kept
- **WHEN** a PLAYER_LOGOUT handler writes to a saved variable
- **THEN** after the reload the addon reads that value

#### Scenario: A global that is not saved is gone
- **WHEN** the addon set a global that the TOC does not declare
- **THEN** after the reload that global is nil until the files set it again

### Requirement: Groups load the addon fresh
An offline block MAY hold `groups` in place of `steps`. Each group SHALL start from a fresh load with the block's mocks and its own added over them, and with its own `savedVariables` or else the block's. Mock counts SHALL start at zero in each group. Each step result SHALL carry its group number, and `ct.py offline` SHALL name such a step `offline.G.N`. A block without groups SHALL keep the names `offline.N`.

#### Scenario: Opposite mocks
- **WHEN** two groups mock the same API with opposite values and each checks its own
- **THEN** both groups pass

#### Scenario: State does not cross groups
- **WHEN** the first group sets a flag through an entry and the second reads it
- **THEN** the second group reads no flag

### Requirement: Level 4 checks events against the client
At level 4 the runner SHALL read the event list of the client the TOC's interface names: `tools/events/era.json` below 16000 and `tools/events/forever.json` from 16000. A missing list SHALL fail the load step. `RegisterEvent` and `RegisterUnitEvent` SHALL raise `Frame:RegisterEvent(): Attempt to register unknown event "NAME"` for an event the list lacks. Before any addon file runs, an `event` step SHALL fail the load step when the list lacks its event, or when the event is documented and the step gives more values than the event carries or fewer than it always carries. Below level 4 any event name SHALL register and fire.

#### Scenario: Unknown event registered
- **WHEN** addon code at level 4 registers `NOT_AN_EVENT`
- **THEN** the call raises the unknown-event error, and registering `MERCHANT_SHOW` works

#### Scenario: Unknown event step
- **WHEN** a level 4 block fires `NOT_AN_EVENT`
- **THEN** the load step fails with "the client has no event NOT_AN_EVENT" and no addon file runs

#### Scenario: Missing value
- **WHEN** a level 4 block fires `BAG_UPDATE` with no values
- **THEN** the load step fails and names the event, the values it carries and the values the step gives

### Requirement: Level 4 runs timers on a virtual clock
At level 4 `GetTime` SHALL start at 1 and `time()` at a fixed epoch, and both SHALL follow a virtual clock. A `wait` step SHALL move the clock on by its seconds and run each `C_Timer.After`, `C_Timer.NewTimer` and `C_Timer.NewTicker` callback that comes due, in order of due time and then of creation, with the clock at each callback's due time. A callback a timer makes SHALL run in the same wait when it comes due. `NewTimer` and `NewTicker` SHALL return a handle with `Cancel` and `IsCancelled` and pass it to the callback, and a ticker SHALL stop after its iterations. A callback that throws SHALL fail the wait step with the error after the other callbacks ran. The clock SHALL go on across a reload, its timers SHALL not, and each group SHALL start at 1. Below level 4 `GetTime` SHALL stay 1 and timers SHALL only queue.

#### Scenario: Timer fires on time
- **WHEN** an entry schedules `C_Timer.After(2, fn)` and the block waits 1.5 seconds, then 0.5 seconds more
- **THEN** `fn` has not run after the first wait and has run with `GetTime()` 3 after the second

#### Scenario: Ticker and cancel
- **WHEN** a ticker of 1 second with 3 iterations and a cancelled timer are made, and the block waits 10 seconds
- **THEN** the ticker ran 3 times and the cancelled timer never ran

#### Scenario: Reload
- **WHEN** a timer is pending and the block waits 2 seconds, then reloads
- **THEN** `GetTime()` is 3 after the reload and the timer never runs

### Requirement: Level 5 gives the client's real surface
At level 5 the runner SHALL build the fake client with the surface of the client the TOC's interface names, `tools/clients/era.json` below 16000 and `tools/clients/forever.json` from 16000, and a missing surface SHALL fail the load step. Only the surface's global functions and `C_` functions SHALL exist. A function the surface lists that the fake client does not model SHALL be a stub that returns nothing, and a Lua alias such as `strsub` or `tinsert` SHALL be the Lua function. `GetBuildInfo` SHALL return the surface's build and interface. A frame of a listed widget type made without a template SHALL have only that type's methods. A mock of a function the surface lacks SHALL fail the load step before any addon file runs.

#### Scenario: Function only on another client
- **WHEN** a level 5 block names a Forever TOC
- **THEN** `GetItemInfo` is nil and `C_Item.GetItemInfo` is a function

#### Scenario: Method typo
- **WHEN** addon code at level 5 reads `SetPointt` on a frame made with `CreateFrame("Frame")`
- **THEN** it reads nil, and at level 4 it reads a function

#### Scenario: Mock of a missing function
- **WHEN** a level 5 block on a Forever TOC mocks `GetItemInfo`
- **THEN** the load step fails with "mock GetItemInfo: the forever client has no such function"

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
At level 7 the fake client SHALL give `wipe`, `strsplit`, `strtrim`, `strjoin`, `strconcat`, `string.split`, `string.trim`, `string.join` and `table.wipe` the behavior the wiki documents for the game's C functions, and the helpers Blizzard defines in Lua (`CopyTable`, `tContains`, `tIndexOf`, `tInvert`, `tDeleteItem`, `Clamp`, `Round`, `Lerp`, `Saturate`, `GenerateClosure`, `nop`, `CreateColor` with `ColorMixin`, `GetClassColor` and the others `docs/authoring-plans.md` lists) SHALL follow Blizzard_SharedXMLBase and Blizzard_SharedXML. Levels 5 and 6 SHALL keep the helpers they had before level 7. `securecall(fn or name, ...)`, `securecallfunction` and `secureexecuterange` SHALL call the function and return its values at every level; an error SHALL go to the current error handler and the call SHALL return nothing. That is a fix and needs no level, as a stub that never calls the function is code the game itself would not run.

#### Scenario: strsplit splits on each byte
- **WHEN** code calls `strsplit("ab", "1ab2")` and `strsplit(":", "a:b:c", 2)`
- **THEN** they return `"1", "", "2"` and `"a", "b:c"`

#### Scenario: securecall with an error handler
- **WHEN** an addon sets its own handler with `seterrorhandler` and calls `securecall` on a function that raises
- **THEN** the handler gets the error and `securecall` returns nothing

### Requirement: Level 7 has the client's measured game data
At level 7 the fake client SHALL take from the client surface (a rev 2 census slice): the game's number, boolean and string globals, every enum with its values, the tables beyond `C_` built from their member types (a function a stub that returns nothing, a table one level down from `nested`, the numbers, booleans and strings from `fields`, a `#<n>` key as the number n), and the named frames, each made of its measured object type with its child keys the first time it is read and kept from then on. `HasScript` SHALL answer from the measured scripts. A global already set SHALL stay. A block at level 6 or below SHALL have none of these.

#### Scenario: Project id
- **WHEN** a level 7 hook reads `WOW_PROJECT_ID` on Era
- **THEN** it reads 2, and nil at level 6

#### Scenario: Named frame
- **WHEN** a level 7 hook reads `Minimap`
- **THEN** it is a frame, and the same frame on the next read

### Requirement: Level 7 frames, events and clocks answer as the game's do
At level 7 a frame's `GetName` SHALL return its name or nil, `GetParent` its parent, `GetAttribute` what `SetAttribute` stored, `GetScript` the handler, `GetAlpha`, `GetScale`, `GetID` and `GetValue` numbers, `GetChecked` a boolean, and `IsProtected` whether a secure template made it. `UnregisterAllEvents` SHALL clear the frame's events, `RegisterAllEvents` SHALL give it every event and return nothing, and `IsEventRegistered` SHALL return true and the units, or false, and false for an event the frame gets only through `RegisterAllEvents` (measured in game). A `HookScript("OnEvent")` hook SHALL run after the handler. Each `wait` step and `ctx.advance` SHALL move the clock in frames of 1/32 second and, after the timers due in each frame, run `OnUpdate(self, elapsed)` for each visible frame. `ctx.combat(true)` SHALL fire PLAYER_REGEN_DISABLED and then set the lockdown; `ctx.combat(false)` SHALL clear it and then fire PLAYER_REGEN_ENABLED; in both, the state drivers SHALL resolve after the event handlers, in the same call (measured in game). `C_AddOns.GetAddOnMetadata` SHALL answer the `Title`, `Notes`, `Author`, `Version` and `X-` fields of the addon's TOC and CheckThat's, and `C_AddOns.IsAddOnLoaded` SHALL answer for both. `GetTimePreciseSec`, `debugprofilestop` and `date` SHALL follow the virtual clock. A block at level 6 or below SHALL get the answers it got before level 7.

#### Scenario: A named frame at levels 6 and 7
- **WHEN** a hook makes `CreateFrame("CheckButton", "CTL7Check")` and reads `GetName()`
- **THEN** it reads `"CTL7Check"` at level 7 and a stub frame at level 6

#### Scenario: OnUpdate on the clock
- **WHEN** a shown frame has an `OnUpdate` script and a hook calls `ctx.advance(1)` at level 7
- **THEN** the script runs 32 times and its `elapsed` values add up to 1, and at level 6 it does not run

#### Scenario: Combat events
- **WHEN** a frame registered PLAYER_REGEN_DISABLED and PLAYER_REGEN_ENABLED and a level 7 hook calls `ctx.combat(true)`, then `ctx.combat(false)`
- **THEN** both handlers read `InCombatLockdown()` as false, and at level 6 neither event fires

### Requirement: Hook steps run the developer's Lua
At level 5 a block MAY name a `hooks` file. The runner SHALL load it once, after the other load checks pass and before the addon loads, and it SHALL return a table of functions. A `{ hook: name }` step SHALL call `hooks[name](ctx, ...)` with the step's `args`, and SHALL judge `returns` and `throws` as for a `call` step; with neither, a hook that returns passes and a hook that raises fails with the error text. A missing file, a file that raises or returns no table, a step naming a function the table lacks, or a hook step without a hooks file SHALL fail the load step before any addon file runs. While a hook runs, every global hidden from addon code SHALL hold the host's value, `require`, `dofile` and `loadfile` included; addon code run through `ctx.fire` or `ctx.advance` SHALL see the hidden names as addon code does, and the addon's own values of those names SHALL be kept across a hook. A global the hooks file reads as nil SHALL NOT be in the nil-read report.

#### Scenario: A hook reads the addon's namespace
- **WHEN** a hook returns `ctx.ns.count` after an event step, and the step expects `returns: [1]`
- **THEN** the step passes when the addon's handler set `ns.count` to 1

#### Scenario: A hook that raises
- **WHEN** a hook calls `ctx.eq(2, 3, "rows")`
- **THEN** the step fails with "rows: expected 3, got 2"

#### Scenario: A missing hook
- **WHEN** a step names `setup` and the hooks file has no `setup`
- **THEN** the load step fails with "hook setup is not in" and the file's path, and no addon file runs

### Requirement: The hook context is a public API
Each hook SHALL get a `ctx` with `ns` (the addon's private namespace of the current load), `client` (`era` or `forever`), `level`, `fire(event, ...)` (returns the number of frames, raises when a handler raises or when the event fails the level 4 event check), `combat(on)` (enters or leaves combat as the fake client models it; at level 7 it fires PLAYER_REGEN_DISABLED before the lockdown and PLAYER_REGEN_ENABLED after it), `advance(seconds)` (moves the virtual clock and runs the timers due, raises when one raises), `mockCalls(api)` (the count for this group), `mock(api, rules)` (replaces the answers of the mock for `api` from the next call, with the shapes of a block's `mocks` entry, `recording` included, and the same allow list; the mock keeps its function and call count, and the new answers stay for the rest of the test or group, across a reload; raises for a name off the allow list, one the client lacks, or another shape), `eq(got, want, what)` and `same(got, want, what)` (deep, cycle-safe, naming the first differing path), `ok(value, what)` (raises when value is false or nil), `raises(fn, text, what)` (raises unless fn raises an error that contains the plain text) and `reload()` (the game's reload as a `reload` step does it, called from the hook or test itself and not from a handler it fires; `ctx.ns` then names the new load's namespace; raises with the step's error text when it fails), `entry(name, ...)` (calls the entry the addon registered under its own name as addon code and returns its values; nil when there is none; raises when the entry raises or in combat), `reports()` (the fact lines `CheckThat.Report` recorded in this load) and `run(event, info)` (`ct test` only, below; raises in an offline block). A `ct test` test SHALL get the same `ctx`. Fields SHALL only be added, never removed or changed in meaning.

#### Scenario: Combat and the clock from a hook
- **WHEN** a hook calls `ctx.combat(true)`, then `ctx.advance(2)`
- **THEN** `InCombatLockdown()` is true in the addon's timer callback that comes due

#### Scenario: A reload from a test
- **WHEN** a test sets a saved variable through the addon, then calls `ctx.reload()`
- **THEN** the addon's new load reads the value, and `ctx.ns` is the new namespace

#### Scenario: An entry from a hook
- **WHEN** the addon registered `CheckThat.Entry("MyAddon", "count", fn)` and a hook calls `ctx.entry("count")`
- **THEN** it returns what `fn` returns, and `ctx.entry("nope")` returns nil

### Requirement: ct test runs the developer's own tests
`ct test [folder]` SHALL run each `test_*.lua` and `*_test.lua` in `<folder>/tests` whose text names `ct.test`, in name order, once for each client the folder has a TOC for, each file and client in its own process, at the runner's newest level. The client of a TOC SHALL come from its `## Interface:` numbers (10000 to 15999 Era, 16000 to 19999 Forever, any other left out), and each client SHALL run with its own number. When two TOCs claim a client, the suffix that client reads (`_Vanilla` or `_Classic`, `_Camelot`) SHALL win, then any other suffix, then the plain name, then the first by name. The addon's name SHALL be the folder's when a TOC is named after it, else the name the TOC files share. Each process SHALL write its result apart from what the test file writes, which the command SHALL show under the file's lines; a process that runs longer than 300 seconds SHALL be stopped and fail. Nil reads of any file in the addon's `tests/` folder SHALL NOT be in the report, and `require` SHALL find files there. A test file SHALL get `ct` as its `...`, with `ct.test(name, [options,] fn)`, `ct.API` (4), `ct.client` (`era` or `forever`, the client this run of the file is for) and `ct.interface` (that client's interface number). Each test SHALL get a fresh load of the addon with `options.mocks` and `options.savedVariables` (the offline block's shapes) and SHALL call `fn(ctx)` with the hook context; it passes when `fn` returns and fails with the error text when it raises or the load fails. `options.clients`, a non-empty list of `era` and `forever` with no gaps, SHALL run the test on those clients only and leave it out, with no line, on the others; any other value fails the file. The global `CheckThat` SHALL be CheckThat's own public table (`Facts.API()`, built from CheckThat's `Facts`, `Entries` and `RunEvents` for each load, with `Commands` checked by CheckThat's `Plan` rules), so `Report` records only while a run is open. `options.checkThat` SHALL set when it loads: `early` (default, before the addon's first file), `late` (nil while the addon's files run and at its `ADDON_LOADED`; then `ADDON_LOADED("CheckThat", containsBindings)` fires before `VARIABLES_LOADED`, `containsBindings` true when `CheckThat/Bindings.xml` exists, and the global is set after the addon's handlers for it) or `missing`, or SHALL be `{ api = n }`: early, with only the functions of API levels 1 to `n` (`Report` 1, `Entry` 2, `OnRun` and `ActiveRun` 3, `Commands` 4) and `API_VERSION` `n`, for a whole number `n` from 1 to CheckThat's `API_VERSION`; any other value fails the file. `ctx.run("start", info)` SHALL open a run for the addon (`info.plan`, `digest`, `runId`, `addon`, with defaults) and `ctx.run("end", info)` end it (`reason` `ended`, `replaced` or `deleted`), through CheckThat's `RunEvents`: `OnRun` gets the event, `ActiveRun` answers, a `start` while a run is open sends `end` with `replaced` first, the run stays open across `ctx.reload()` and `start` comes again when the addon registers, and `ctx.run` raises when the callback raises, when `end` finds no open run, or for an unknown event or reason; `ctx.reload()` raises when the callback raises at the new load's `start`. An entry or callback that `ctx.entry` or `ctx.run` calls SHALL run under the handler's script-time budget. `CheckThat` SHALL NOT be in the nil-read report of a `ct test` run. An offline block SHALL keep its older fake CheckThat. The command SHALL print one line for each test and client, the nil-read report for each client, and a summary, and SHALL exit 1 when a test fails and 2 when the folder has no TOC, no test file, no test matches `--name`, or `clients` leaves no test to run on the clients that run. A matching file whose text never names `ct.test` as a word (`subject.test` does not count) SHALL be skipped and listed after the nil-read report; when every matching file is skipped the command SHALL exit 2 and say they are for another runner. `--client` SHALL narrow the run to one client and fail when the folder has no TOC for it. `--tests DIR` SHALL look in `DIR` in place of `<folder>/tests`, `require` SHALL find files in `DIR`, and the command SHALL exit 2 when `DIR` is not a folder or holds no such file. `-j N` / `--jobs N` SHALL run up to `N` file-and-client processes in parallel (default CPU count up to 8, preserving deterministic output order; `N < 1` exits 2). `--fail-fast` SHALL run serially and stop after the first failing test file. `--strict` SHALL fail the run (exit 1) when an error reaches the default error handler at level 9 (unless the test sets `options.failOnError = false`), when an addon calls an unmodeled stub (excluding typed defaults), or when a global present in a uniquely matched local census manifest is read as nil (emitting a warning when no single manifest matches), and SHALL include the strict failure count in the text summary when non-zero. `options.failOnError` (boolean, `ct.API` 4) SHALL override `--strict` per test at level 9 (`true` fails the test on a handled error; `false` opts out under `--strict`; any non-boolean value fails the file). `--format text|json|junit` SHALL select the output format (`text` default; `json` writes a `format: 1` manifest including `outputs`; `junit` writes XML-safe JUnit with `<system-out>`), and `-o FILE` / `--out FILE` SHALL write the formatted output to `FILE`.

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

### Requirement: ct test runs the newest level and a test may keep an older one
`ct test` SHALL run each test at the newest level unless its options hold `level` (a whole number from 7 to the newest). `ct.API` SHALL be 3. At level 8 and above `ctx.addonSent()` SHALL return the addon messages sent so far, each `{ prefix, message, chatType, target }`. At level 9 the option `state` SHALL set the starting character state, in the shape `ctx.character` takes, and the runner SHALL apply it again at each reload.

#### Scenario: A test keeps level 7
- **WHEN** a test file has a test with `{ level = 7 }`, one with `{ level = 8 }`, one without, and one with `{ level = 10 }`
- **THEN** the first runs at level 7, the second at level 8, the third at level 9, and the file fails with "level is a whole number from 7 to 9"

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
