## MODIFIED Requirements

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

### Requirement: ct test runs the developer's own tests
`ct test [folder]` SHALL run each `test_*.lua` and `*_test.lua` in `<folder>/tests` whose text names `ct.test`, in name order, once for each client the folder has a TOC for, each file and client in its own process, at the runner's newest level. The client of a TOC SHALL come from its `## Interface:` numbers (10000 to 15999 Era, 16000 to 19999 Forever, any other left out), and each client SHALL run with its own number. When two TOCs claim a client, the suffix that client reads (`_Vanilla` or `_Classic`, `_Camelot`) SHALL win, then any other suffix, then the plain name, then the first by name. The addon's name SHALL be the folder's when a TOC is named after it, else the name the TOC files share. Each process SHALL write its result apart from what the test file writes, which the command SHALL show under the file's lines; a process that runs longer than 300 seconds SHALL be stopped and fail. Nil reads of any file in the addon's `tests/` folder SHALL NOT be in the report, and `require` SHALL find files there. A test file SHALL get `ct` as its `...`, with `ct.test(name, [options,] fn)`, `ct.API` (1), `ct.client` (`era` or `forever`, the client this run of the file is for) and `ct.interface` (that client's interface number). Each test SHALL get a fresh load of the addon with `options.mocks` and `options.savedVariables` (the offline block's shapes) and SHALL call `fn(ctx)` with the hook context; it passes when `fn` returns and fails with the error text when it raises or the load fails. `options.clients`, a non-empty list of `era` and `forever` with no gaps, SHALL run the test on those clients only and leave it out, with no line, on the others; any other value fails the file. The global `CheckThat` SHALL be CheckThat's own public table (`Facts.API()`, built from CheckThat's `Facts`, `Entries` and `RunEvents` for each load, with `Commands` checked by CheckThat's `Plan` rules), so `Report` records only while a run is open. `options.checkThat` SHALL set when it loads: `early` (default, before the addon's first file), `late` (nil while the addon's files run and at its `ADDON_LOADED`; then `ADDON_LOADED("CheckThat", containsBindings)` fires before `VARIABLES_LOADED`, `containsBindings` true when `CheckThat/Bindings.xml` exists, and the global is set after the addon's handlers for it) or `missing`, or SHALL be `{ api = n }`: early, with only the functions of API levels 1 to `n` (`Report` 1, `Entry` 2, `OnRun` and `ActiveRun` 3, `Commands` 4) and `API_VERSION` `n`, for a whole number `n` from 1 to CheckThat's `API_VERSION`; any other value fails the file. `ctx.run("start", info)` SHALL open a run for the addon (`info.plan`, `digest`, `runId`, `addon`, with defaults) and `ctx.run("end", info)` end it (`reason` `ended`, `replaced` or `deleted`), through CheckThat's `RunEvents`: `OnRun` gets the event, `ActiveRun` answers, a `start` while a run is open sends `end` with `replaced` first, the run stays open across `ctx.reload()` and `start` comes again when the addon registers, and `ctx.run` raises when the callback raises, when `end` finds no open run, or for an unknown event or reason; `ctx.reload()` raises when the callback raises at the new load's `start`. An entry or callback that `ctx.entry` or `ctx.run` calls SHALL run under the handler's script-time budget. `CheckThat` SHALL NOT be in the nil-read report of a `ct test` run. An offline block SHALL keep its older fake CheckThat. The command SHALL print one line for each test and client, the nil-read report for each client, and a summary, and SHALL exit 1 when a test fails and 2 when the folder has no TOC, no test file, no test matches `--name`, or `clients` leaves no test to run on the clients that run. A matching file whose text never names `ct.test` as a word (`subject.test` does not count) SHALL be skipped and listed after the nil-read report; when every matching file is skipped the command SHALL exit 2 and say they are for another runner. `--client` SHALL narrow the run to one client and fail when the folder has no TOC for it. `--tests DIR` SHALL look in `DIR` in place of `<folder>/tests`, `require` SHALL find files in `DIR`, and the command SHALL exit 2 when `DIR` is not a folder or holds no such file.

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
