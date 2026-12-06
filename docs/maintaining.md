# Maintain CheckThat

Contributor guide for maintaining CheckThat's own plans, client API surfaces, bundled recordings, run-results format, and built-in addon metadata.

For local environment setup, coding rules, and pull request workflow, see [Contributing](../CONTRIBUTING.md). For tagging releases and publishing the addon, plugin, and toolkit zip, see [Publishing](publishing.md).

## Plans in this repository

- **`plans/<addon>.yaml`** are short sample plans (4 to 7 steps each) compiled by `make build` into `build/*.ct`. KeepThat and ClosestVendor keep their plans of record in their own repositories (`tests/fixtures/keepthat.yaml` is a short test fixture; the Python suite also validates `../wow-keepthat/plans/` when that checkout exists).
- **`plans/selftest.yaml`** is CheckThat's own self-test plan (16 steps, 17 after `cases` expand) exercising every check type: log lines, fact operators, counts, state probes, quiet error sources, and `cases`. Run `make builtin` after editing `plans/selftest.yaml` to update the compiled string embedded in `CheckThat/Model/BuiltIn.lua` (`tools/test_ct.py` fails if they diverge).
- **`plans/full/`** holds full conversions of sibling test plans. Tests validate them; `make build` does not compile them. Compile one manually with `.venv/bin/python tools/ct.py compile plans/full/<name>.yaml -o build/<name>-full.ct`.
- **`plans/checkthat-0.16.yaml`** tests Remove from run and result key bindings on `forever-camelot`.
- **`plans/checkthat-0.16-picker.yaml`** tests the category picker and paged Home list alongside `plans/checkthat-picker-fixture.yaml` (a 26-category fixture plan for inspecting the start screen).
- **`plans/checkthat-0.21.yaml`** tests the action checklist, result pause, async start-of-run checks, class-gated steps, and run-scoped error checks (run on a non-Mage character on each client).
- **`plans/checkthat-openrun.owner.yaml` and `plans/checkthat-openrun.viewer.yaml`** are a two-character role set verifying that another character cannot open a run owned by the first character while Export run and Delete run still work. Run the owner plan first.
- **Replay hooks.** `tests/replay/checkthat-0.17.lua` is an example hooks file for `luajit tests/replay_plan.lua build/<plan>.ct [hooks.lua]` (or `ct replay-flow --hooks`). `tests/test_replay.lua` replays it on every `make test`.

## Client census

`/ct census` in game records the globals, `C_` namespaces, and widget methods that the running WoW client defines ([Client census](features.md#client-census)).

The census takes several minutes on Forever and pauses in combat. The debug log shows `[census] values ... skipped <k>` just before the done line. Strings and template names are packed into saved strings ("name" byte 31 "value" byte 30, 400 to a string), so the saved file stays far below Lua's limit of distinct constants, and `Enum` is read up to 10,000 members. Before running `/ct census`, disable every other addon: the census keeps only `C_` namespace members owned by the game, so a function replaced by another addon is omitted. `tools/client_slice.py` refuses any census listing addons other than `CheckThat` and `CTProbe` unless you pass `--other-addons-ok`. Wait for `"Client census complete"`, type `/reload`, then export:

```sh
.venv/bin/python tools/ct.py census [--wow <game dir> | --src <WTF dir>] [-o <folder>]
.venv/bin/python tools/ct.py census --diff tests/manifests/era-1.15.8.json tests/manifests/era-1.15.9.json
```

- `census` reads `CheckThat.lua` from SavedVariables (using the same search rules as `collect`) and writes `tests/manifests/<client>-<build>.json` (`era` for interface below `16000`, `forever` for `16000` and above). Each file stores only the newest census of its client. If no census is found, it exits `1`.
- A manifest records `format`, `client`, `build`, `interface`, `date`, `addons`, `globals`, `tables`, `widgets`, `unavailable`, `truncated` (tables cut at 2000 members), and `unfiltered: true` if the client could not distinguish all game globals from addon globals. A census from 1.1.0 on adds `rev: 2`, `locale`, `values`, `strings` (unpacked), `enums`, `keyed`, `fields`, `nested`, `insecureMembers`, `proxies`, `frames` (`{kind, protected, keys}` or `{forbidden}`), `scripts`, `templates` (name to type) and `skipped` ([Client census](features.md#client-census)). A census from 1.2.0 on adds `rev: 3`, `returns` (name to the list of values), `cvars` (name to default), `fonts` (name to path, size, flags) and `qualityColors` ("0" to "8" to r, g, b, hex); the slice carries them as offline level 8's measured answers (`returns` as `{n, v}`, so a trailing nil is kept).
- `--diff OLD NEW` prints `+` (added), `-` (removed), and `~ name: old -> new` (type changed) across globals, table members, and widget methods, and for a rev 2 manifest also values, strings, enum values, frame kinds and templates.
- Raw manifests stay local (git-ignored) because they list loaded addons and addon globals. To update the committed fake-client surfaces in `tools/clients/<client>.json`:

  ```sh
  python3 tools/client_slice.py tests/manifests/<client>-<build>.json <wow-ui-source checkout> \
      --keep tools/clients/<client>.json --review /tmp/review.txt > /tmp/next.json
  ```

  From a rev 4 census a frame entry in the slice can carry `objType`, the type its metatable names, where it differs from its kind (#393). For a rev 2 census the slice also carries the game data the fake client uses at offline level 7: `values`, `strings`, `enums`, the tables beyond `C_` (`tables`, `keyed`, `fields`, `nested`), `frames`, `scripts`, `templateNames`, `proxies` and `locale`. Names CheckThat, CTProbe or the Ace libraries made are left out, and so is a forbidden frame. Inspect `/tmp/review.txt` (names not confirmed by Blizzard's UI source, plus `functions kept from the previous slice` such as load-on-demand UIs). An `unfiltered` census also requires `--unfiltered-ok` after reviewing the lists. Move the reviewed file to `tools/clients/<client>.json`, then re-apply XML template mixins and the measured tooltip hook path (a new census slice drops both keys):

  ```sh
  python3 tools/template_slice.py tools/clients/<client>.json <wow-ui-source checkout> \
      BackdropTemplate UIPanelButtonTemplate UIPanelScrollFrameTemplate UICheckButtonTemplate UIDropDownMenuTemplate GameTooltipTemplate \
      --tooltip-hooks script -o tools/clients/<client>.json
  ```

  Use `--tooltip-hooks script` for Era (`OnTooltipSetItem`) and `--tooltip-hooks processor` for Forever (`TooltipDataProcessor`).

- **Client event lists.** `tools/events/era.json` and `tools/events/forever.json` are generated from Blizzard's published UI source with:

  ```sh
  luajit tools/events_manifest.lua <wow-ui-source checkout> <client> <interface>
  ```

  Events registered only in Blizzard Lua (without API docs) are marked `documented: false` and skip payload arity checks.

## Bundled recordings

Addon authors can record their own calls with CTProbe and `-o` ([Record your own calls](offline-and-recordings.md#record-your-own-calls)). This section documents maintaining CheckThat's bundled `tools/recordings/<client>.json` files.

In a CheckThat checkout, `.venv/bin/python tools/ct.py recordings --src <CTProbe.lua>` writes `tools/recordings/<client>.json` directly (determining `era` or `forever` from the recorded `GetBuildInfo()`). It strips character level, specialization, and unique IDs from item links, blanks auction bidder/seller fields, and drops calls that errored, took `nil` arguments, targeted `player`, returned functions or truncated tables (>32 keys or depth >3), or were recorded by type only. A test verifies no committed recording names a character or realm.

### Harvesting game data (level 8)

`/ctp harvest maps`, `/ctp harvest spells <first> <last>` (CTProbe v13, #373) and `/ctp harvest items <first> <last>` (v15) record the map tree, spell names and icons, and item names, quality, item level, equip location, icon and class ids. An item the client has not cached is requested and read when its data loads; the scan ends when nothing is pending or 3 seconds pass without an answer. Since CTProbe v18 each harvested row is saved as one string, `/ctp collect` runs in parts that each end with a `/reload`, and a Forever scan makes at most 20 requests a frame; `ct recordings` reads the packed rows and the v17 tables. `ct.py recordings --src <CTProbe.lua>` writes `tools/recordings/<client>-maps.json`, `<client>-spells.json` and `<client>-items.json` (`format` 1; only names, types, parents, instances, world rectangles, icons and item fields that are the same for every player). Run it once per client build and check the file sizes before a pull request. CTProbe v17 adds `/ctp harvest atlases`, `traits`, `itemclasses` and `spellflags <first> <last>`, more item fields (the return count and nil positions, family, stats, item spell, set, keystone flag, and the `GetItemInfoInstant` row of an id with no info), and `/ctp measure widgets`. `ct.py recordings` writes `<client>-atlases.json`, `-traits.json`, `-itemclasses.json`, `-spellflags.json` and `-widgets.json` beside the others; each field is copied by name, so a rank, a loadout, a config name, a GUID or free text a probe left in a table never reaches a file. `/ctp collect` runs the whole session in order and resumes after a `/reload`. The atlas name list `tools/ctprobe/CTProbe/AtlasNames.lua` is made by `tools/ctprobe/gen_atlas_names.py` from the wow-ui-source folders (names only); make it again when Blizzard's UI source changes. The session script is in [`tools/ctprobe/README.md`](../tools/ctprobe/README.md).

### Measure return values (level 9)

`/ctp values` (CTProbe v16) records, on a tester's character, what the read-only game functions return that the fake client still answers with a typed default or a chosen value. The function list is fixed in `tools/ctprobe/CTProbe/CTProbe.lua` (`VALUE_NAMES`): the `api` and `cApi` names of the coverage report that are not modeled or measured, used by 3 or more addon families in `tools/clients/usage.json`, and that read and never act. To rebuild it: run `python3 tools/coverage.py`, take those names from `build/coverage/<client>.json`, keep the Get, Is, Has, Can, Num, Find, Should, Does, Are and Unit reads, and drop what holds the tester's text (mail, chat, friends, rosters, money, realm and unit names). `tests/test_ctprobe.lua` checks the list holds only reads. Steps for the tester: `tools/ctprobe/README.md`, "Measure return values for level 9". `ct.py values --src <CTProbe.lua>` then writes `tools/clients/measured-values.json`: it refuses a name or argument list that is not the probe's, keeps numbers, booleans and tables of them, and redacts every string that the client's census (`tools/clients/<client>.json`), `tools/recordings/<client>-maps.json`, `-spells.json` or `-items.json`, an enum token, a colour code, a game path or the GUID placeholder does not hold. A second import keeps, for each argument list, the record with more returns. `tests/fake_measured.lua` reads the file at level 9; `tools/coverage_probe.lua` counts an answer from it as measured. Run `python3 tools/coverage.py` after an import to see the change. The file is data from a tester: read the diff for any string that should not be there before a pull request.

### Rank the game API by addon use and measure coverage (level 9)

Three maintainer tools decide what the fake client models next. None runs in a player's game, and none runs addon code.

- `python3 tools/corpus_scan.py fetch` downloads the pinned public repositories of `tools/corpus.json` (each at a commit; only `.lua`, `.xml`, `.toc` and `.pkgmeta` files) to `build/corpus`. `python3 tools/corpus_scan.py scan` reads that source statically and writes `tools/clients/usage.json`: for each game-defined name (API functions, `C_` namespaces, widget methods, frames, events, templates, enums and helpers, matched against the client slices) the number of addon families that use it. Addon code and addon names are never written. `scan --local <AddOns folder> --out build/usage-local.json` ranks a folder of your own instead and stays local.
- `python3 tools/coverage.py [--client era|forever] [--top N]` asks the newest fake client (through `tools/coverage_probe.lua`, `luajit tools/coverage_probe.lua <client> <names file>`) how it answers each ranked name and sorts it into modeled, measured, defaulted (chosen or typed), stub (answers nothing) or missing. It prints the share answered, weighted by use, the top names still uncovered and the change since the last run. It writes `build/coverage/<client>.json`; the previous file is the baseline.
- `luajit tools/function_returns.lua era=<dir> forever=<dir>` reads the `Blizzard_APIDocumentationGenerated` folder of each wow-ui-source branch and writes `tools/clients/function-returns.json`, the documented return types (and, in the optional `arrays` key, which table returns are lists) of the game functions that level 9's typed defaults (`tests/fake_typed.lua`) answer. `tools/templates_from_source.lua` writes `tools/clients/templates.json` the same way; its entries marked `"since": 9` are the templates level 9 added, and a level 8 entry whose source has more children carries the new definition under `"v9"`.

- `tools/clients/undocumented-returns.json` holds the signatures of the most used globals that the generated documentation lacks (the "undocumented" cause of `tools/coverage.py`), for level 9's typed defaults. It was made on 2026-12-05 from warcraft.wiki.gg pages (one page "API <Name>" per name, read through the wow-api MCP server's `get_wiki_page`), for the names with the most uses until the undocumented names left had under 2% of the calls or the wiki had no page; a one-off extraction script read each page's Arguments and Returns, and no script is kept. Each entry is `{ returns = [[name, type, nilable]], args = [[name, type]], wiki = "<page title>" }`; `lookup` marks a function that looks up a record by id. A return is nilable where the page marks it `?`, says nil, or is a link, texture or item id; when the first return is nilable all are. Check the page again by hand when you add a name. Entries added by hand from Blizzard's own calls (feat/l9-undoc2) carry `"source": "hand"` and the page that exists (`wiki`) or the call site read (`blizzard`, `flavor:file:line`).

- `luajit tools/frame_fields_from_source.lua era=<dir> forever=<dir>` reads the XML and Lua of each wow-ui-source branch and writes `tools/clients/frame-fields.json`: for each frame the census names, the fields its mixin `OnLoad` or `Init` sets on `self` with a simple constructor and its `parentKey` children, nested (#399). Offline level 9 reads it.

Committed: `tools/corpus.json`, `tools/clients/usage.json`, `tools/clients/function-returns.json`, `tools/clients/undocumented-returns.json` and `tools/clients/templates.json`. Local only (in `build/`, ignored by Git): the downloaded corpus, the coverage results and any `--local` ranking. Run `scan` again after you change `tools/corpus.json` or a client slice, and review the diff of `usage.json` for names that are not game names. `tools/test_corpus_scan.py` tests the scan and the coverage measure.

### Recording window scenes in game

Vendor, trainer, and auction calls return nothing unless their window is open, so CTProbe captures them via window events:

1. In game, run `/ctp record`, then `/ctp record arm` (or `/ctp record arm class browse` to arm specific scenes). Arming lasts until `/reload` and clears earlier window rows so vendors never mix.
2. Open and close each window:
   - A vendor selling armor or weapons fills the `gear` scene (`gear:GetMerchantItemInfo(1)`, `gear:GetMoney()`).
   - Any other goods vendor fills the plain vendor scene (`GetMerchantItemInfo(1)`). On Forever, each vendor row also records `C_MerchantFrame.GetItemInfo(i)`.
   - A class trainer (`IsTradeskillTrainer()` nil/false) fills `class` (up to 10 non-header rows); a profession trainer fills the plain trainer scene (3 rows). Tick **Unavailable** and **Used** in the trainer filter if no rows appear.
   - An auction search fills the auction scene (Era waits until return 18 is populated; Forever records `browse`, `itemsearch`, and `commodity` scenes separately via `C_AuctionHouse`).
3. Run `/ctp record status` to check which scenes are still waiting.
4. Type `/reload` and log out, then run `ct.py recordings --src <CTProbe.lua> [--merge]`.

`ct.py recordings` tags window calls with `"window": "merchant" | "trainer" | "auction"` and writes `"format": 1, "rev": 5` (rev 2 added `window`, rev 3 scene prefixes, rev 4 `source`, rev 5 table returns and arguments). `BuyMerchantItem` is never recorded; plans test purchases with a spy in the fake client. Balance calls recorded beside a window scene (`gear:GetMoney()`, `trainer:GetMoney()`, `merchant:GetMoney()`) keep their numeric value so cost checks have real amounts without naming any character.

### Measure the fake client's guesses

CTProbe v10 also measures what the level 7 fake client guesses (#298): new-frame defaults, combat and state-driver order, item data events, scanning tooltips, `ChatFrame1`'s chat events, `MODIFIER_STATE_CHANGED` and `Click` on a hidden button, in `CTProbeDB.measure`. The `!CTEarly` probe beside it records when CheckThat's global appears for an addon that loads first, for a frame made before AceAddon's frame and one made after, in one login (#286). CTProbe v15 adds `/ctp shapes`: the count and Lua type of what about 150 undocumented read-only functions return (never a value), saved in `CTProbeDB.shapes`. After `/reload`, `tools/ct shapes --src <CTProbe.lua>` merges it into `tools/clients/measured-shapes.json` (`format` 1, `clients.<era|forever>.<Name>` with `args`, `n` and `types`); run it on Era and Forever. A later run only adds or replaces functions. Follow the session script in [`tools/ctprobe/README.md`](../tools/ctprobe/README.md) on Era and Forever, then record the results in `docs/contracts.md`.

### Contribute a call the bundled recordings lack

To propose a call you recorded with CTProbe for CheckThat's bundled recordings:

```sh
ct recordings --src "<CTProbe.lua>" --contribute
```

This prints a ready-to-paste slice between `---8<--- contribute:<client>` markers containing calls that `tools/recordings/<client>.json` lacks or holds in a different shape, without writing any file (so an installed copy needs no `-o`). It lists calls omitted as `already recorded`, `differs from signature` (needs a maintainer check against `tools/recordings/signatures.json`), or `left out`. `GetBuildInfo()` is never emitted.

Before opening a pull request with a slice:

- Generate it from an actual `/ctp record` run on the client and build you state in the PR—do not hand-edit the slice.
- Review every line to confirm no character, guild, or realm name appears.
- Keep scene prefixes (`gear:`, `class:`, `browse:`) on window rows.
- Explain why the call is worth mocking and whether it adds or replaces an entry.

### Signatures and entries not recorded in game

`tools/recordings/signatures.json` specifies each recorded call's return names, types, `nilable` positions, `oneornil` positions, structure definitions (`MerchantItemInfo`, `ItemSearchResultInfo`, `list<BrowseResultInfo>`), and Blizzard source reference (`ref`). Function existence per client comes from `tools/clients/<client>.json`, not Blizzard's UI source alone (for example, Forever defines `GetTrainerServiceLevelReq` even though its trainer UI does not call it). `tools/test_ct.py` fails if any committed recording disagrees with `signatures.json`, and `ct.py recordings` reports `differs from signature`.

Entries not recorded directly in game carry `"source": { "kind": "source" | "wiki" | "database" | "authored", "ref": "..." }`:

- When a real `/ctp record` run captures an entry that has `source`, `ct.py recordings` prints `confirmed` (matching count, nils, and types) or `changed`, and replaces it with the live measurement.
- Recording a scene replaces all derived rows for that scene (`replaced`) so authored and measured rows never mix.
- Running without `--merge` prints `dropped` for labels absent from the new run; `--merge` keeps them.
- **Provenance notes:** Class trainer rows, Forever thread vendor rows, and Forever auction rows were measured in game on 2026-11-27. Forever's gear vendor rows (`gear:C_MerchantFrame.GetItemInfo(1..3)`: Shortsword, Bastard Sword, Hand Axe at 54, 104, and 82 copper) are `database` entries from DB2 `ItemSparse` and `Item` (build `1.60.1.71139`).
- **Trainer rank differences:** On Era, `GetTrainerServiceInfo` returns `nil` for rank text (return 2) on many class spells; on Forever, rank is return 5 and may be `""`.
- **Legacy mock allow-list:** Below offline level 5, only APIs in `Runner.MOCKABLE` (`tools/entry_runner.lua`) can be mocked; from level 5 onward, any client surface function outside `Runner.UNMOCKABLE` and Lua builtins is mockable. See [Measured contracts](contracts.md#vendor-trainer-and-auction-calls-source-reviewed-2026-11-26).

## Changing the run-results format

See [Results format](results-format.md) for the reader contract and revision history.

- **Additive change (new optional key):**
  1. Raise `Run.FORMAT_REV` in `CheckThat/Model/Run.lua`.
  2. Update `Current: **ct 1, formatRev <N>.**` and add a row to the Revisions table in `docs/results-format.md`.
  3. Add the key to `schema/run-results.schema.json`.
  4. Document its behavior in `docs/features.md`.
  5. Ensure every reader tolerates the key's absence. `tools/test_ct.py` fails if `docs/results-format.md`, the schema, and `Run.lua` disagree, or if the addon writes a key not listed in the schema.
- **Breaking change:** Raise `Run.MAJOR` in `CheckThat/Model/Run.lua` and `SUPPORTED_MAJOR` in `tools/ct.py` only when an additive change is impossible. Write a migration, keep reading the old major version, and document the change under `Changed:` in `CHANGELOG.md`.

## Known-addon log sources

`LOGS` in `tools/ct.py` stores built-in saved-variable metadata (global name, path, format, cap) used by `ct from-md` and default `ct collect` (when `--plan` is omitted) for CheckThat and its known sibling addons. When adding or updating one of those built-in entries, update `LOGS` in `tools/ct.py` and record the measured format in `docs/contracts.md`. External addon plans do not need an entry in `LOGS`: they declare their own `logs:` block and pass `--plan` to `ct collect`.
