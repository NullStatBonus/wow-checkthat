# Maintain CheckThat

Contributor guide for maintaining CheckThat's own plans, client API surfaces, bundled recordings, run-results format, and built-in addon metadata.

For local environment setup, coding rules, and pull request workflow, see [Contributing](../CONTRIBUTING.md). For tagging releases and publishing the addon, plugin, and toolkit zip, see [Publishing](publishing.md).

## Running the tests

- `make test` is the full suite: build, the Lua tests, then the Python tests. The order matters, because two Python tests read `build/export-runs.json` and `build/hits-run.json`, which two Lua tests write. Each step runs its files or test classes in parallel (`tests/run.lua`, `tools/run_py_tests.py`). `JOBS=N` sets the number of processes (default: the number of cores, at most 8; `JOBS=1` runs one at a time).
- `make test-fast` is for development: the same Lua suite, then the Python tests that do not start luajit or make. Those tests show as skipped. A test counts as slow when it starts luajit or make by name: directly, through a shell command, or through a child process such as `tools/ct.py`. Run `make test` before you push.
- `luajit tests/run.lua [-j N] [file-pattern [test-name]]` runs a subset. Each file prints its output as one block when it ends. A file that never reports a result fails the run. `CT_JOBS` sets the number of processes like `-j`.
- `make test` and `make test-fast` end with `make test-rego`, the change-gate rule tests (`conftest verify --policy policy`). Without conftest they print one skip line; CI installs it, so the rule tests always run there.
- `make mutate` runs each mutant's suite with one test process (`CT_JOBS=1`) because the mutants already run side by side. A suite that runs past `--timeout` is listed as timed out, apart from the killed and surviving mutants.

## Change gates

The process rules in `AGENTS.md` that govern a change as a whole are checked by machine. The rules are in `policy/gates.rego` (Rego, run by [conftest](https://www.conftest.dev/install/)); their tests are in `policy/gates_test.rego`.

- **Install conftest** once: `brew install conftest` on macOS, or a release binary from the conftest site. CI pins the version and checksum in `.github/workflows/ci.yml` and `.github/workflows/python-tools.yml` (the Windows zip).
- **Facts.** `python3 tools/gates.py facts` prints what the rules read: the changed paths, the added or modified paths (`added_or_modified`, from `git diff --name-status`), the TOC versions before and after, the top CHANGELOG section and the lines of every new section (entries, other lines, empty sections), the `checkthat:` version, `last_tag` (the newest release tag reachable from the base, `v` and a digit as in `v1.3.0`, or null), `tag_version` (the TOC version at that tag, or null when there is no tag or its TOC has no version line) and `addon_since_tag` (the paths under `CheckThat/`, TOC files left out, that differ between that tag and the index), the active OpenSpec changes and the keys removed, retyped or newly required in `schema/*.json` (read by schema position: a property named `type` is a name, and a boolean schema in place of an object schema counts as retyped), and each schema there that accepted anything (`true`, or an absent `additionalProperties` or `unevaluatedProperties`) and now limits it (`tightened`). Paths are read with `git -z`, so a name with non-ASCII bytes matches as written. The gates need git 2.34 or later. The base is `GATE_BASE`, else the merge base of `HEAD` and `origin/main`. Values after the change come from the index, so staged files count and unstaged edits do not.
- **`make gates`** writes `build/gate-facts.json` and runs the rules on it. It prints each `deny` (blocks) and `warn` (reports), and exits non-zero on a `deny` or when it cannot run.
- **`make verify`** runs `make test` and `make check`, then writes `build/verify.json` (the tested tree, the commit, the time and both exit codes) only when both pass and no file changed while they ran. A failed run removes any older stamp.
- **The rules:** G0 the facts have the expected shape, each array element too (an object with the keys the rules read, or a string), so a missing key blocks and never lets a rule pass in silence; G1 no active OpenSpec change; G2 the TOC version rises with addon code and only with it, the same in both TOC files (addon code without a bump is a warning, so code can land while the bump waits; a later commit may raise the version with no addon change in it when addon code changed since the last release tag; a version that changes without rising is blocked, with or without addon code, unless it goes down to a version at or above the one at the last release tag and below the base, in semver order, which is how unreleased bumps are reverted (with `v1.3.0` tagged and unreleased bumps to 1.3.1 and 1.4.0, 1.4.0 may go back to 1.3.1 or 1.3.0, never to 1.2.0 or 1.3.0-beta); such a revert also needs the top CHANGELOG section and `checkthat:` at or below the new version; a version that does not parse is blocked; a released version never goes back, so undo it with a new, higher one); G3 a `## <version>` CHANGELOG section with each bump and only with a bump; G4 every line of a new section is a `- ` entry (no other bullet, paragraph or empty section), entries start with `New:`, `Changed:`, `Fixed:` or `Removed:`, in that order, with at most 20 words a sentence; G5 `checkthat:` in `docs/agent-integration.md` names the new version; G6 a `.lua` or `.xml` change under `CheckThat/` (outside `Libs/`) comes with an added or modified `tests/test_*.lua`, `tests/*helpers*.lua`, `tests/replay/*.lua`, `tools/test_*.py` or `plans/selftest.yaml` (a deleted test or a fixture does not count); G7 `schema/*.json` changes only by addition unless the major version rises. Warnings only: G2 a file under `CheckThat/` changed (a TOC file too, such as a new `## Interface` line) and the version did not change, or a file beyond the TOC files changed with a version that went down; G8 a CHANGELOG edit without a bump; G9 `Core/Slash.lua` without `docs/commands.md`, or `Core/Defaults.lua` or `Options/` without `docs/settings.md`.
- **Claude Code hook.** `.claude/settings.json` runs `tools/gates.py hook` before each Bash call. For `git commit` it judges what the commit will record: the index plus each `git add` earlier in the same command and the commit's `-a`; a commit with paths (and no `-i`) records `HEAD` plus those paths only, so staged files outside them do not count. It blocks the commit on a `deny`, and `git push` and `git tag <name>` on a `deny` or when `build/verify.json` is not for the tree they send (`HEAD`, or the commit made earlier in the same command). A push or tag alone is judged on `HEAD`: files that are staged but not committed are not sent, so they do not count. It also blocks when conftest is missing, the facts fail or the hook itself fails. Commits from a terminal are not checked; the `gates` CI job checks every pull request against its base. When a line commits more than once, the hook judges the final state. The hook command in `.claude/settings.json` lets a command through when `tools/gates.py` is missing (a checkout without the gates) and blocks (exit 2) when the script ends in any other way than 0 or 2. The stamp is a local guard only: CI has no stamp check, and its `test` job reruns the whole suite on every pull request.
- **What the hook reads.** The hook reads the command line, not a shell. It splits the line into simple commands and ignores redirections, comments and line continuations. It looks inside `( )`, backticks and `$( )` (inside double quotes too; single quotes run nothing), `bash -c` / `sh -c` strings, `if`/`then`/`do`/`{ }`/`!` and the wrappers `sudo`, `env`, `time`, `nice`, `nohup`, `command`, `exec` and `xargs`, and treats `gh release create` like a tag, wherever its options are (`gh release --repo o/r create v1`). `&>` and `&>>` are redirections like `>` and `2>`. A heredoc body is data, whatever its delimiter word (`<<EOF`, `<<'EOF'`, `<<END-MSG`), unless a shell on the same line reads it (`bash <<EOF`, `cat <<EOF | sh`, `sh <<< "..."`): then the body is read as commands. `(( ))` and `$(( ))` are arithmetic, so `<<` inside them starts no heredoc. A `$( )` inside double quotes is one piece of its argument, whatever quotes, parentheses or heredoc it holds, so a commit message from `-m "$(cat <<'EOF' ... EOF)"` is never read as commands or paths.
- **When the hook cannot follow a line, it judges the working copy** as `git add -A` would stage it, in a temporary index (the real index is never touched). It never passes such a line in silence and never fails on it. Two cases. Staging it cannot replay counts as `git add -A` before the commit that follows: `git mv`, `git rm`, `git apply`, `git update-index`, `git read-tree`, `git restore`, `git reset`, `git merge`, `git cherry-pick`, `git revert`, `git checkout` with paths (a change of branch keeps the index), `git stash pop` or `apply`, `xargs git add`, `--pathspec-from-file`, `-p` and `--interactive`, a `git add` (or commit paths) that git refuses as written, such as `"$f"`, `$(...)`, `{a,b}`, `~` or a missing path, and git behind a command the hook does not know (`timeout 9 git add f`). A guess: a simple command that the hook did not read as git, whose text names `git` as a command word (not `.git/`, not part of a path or a name) with `commit`, `push` or `tag` as a word after it, or `gh` ... `release create` (`timeout 60 git push`, `eval "git push"`, `su -c 'git push'`). The hook judges a guess as a commit of the working copy and a push, and the stamp may be for `HEAD`, the index or the working copy. Quoted text counts only when the command can run a string (`eval`, `-c`). A git command the hook did read is never a guess, so `git log --grep push`, `git stash push -m wip`, `git fetch origin tag v1.3.0`, `git config push.default current`, a commit message that names `git push` and `grep "git push" docs` all pass.
- **Folders.** The hook judges each step in the repository it runs in and checks only repositories that hold `tools/gates.py` and `policy/`, each with its own index and stamp. It follows `cd <dir>`, `pushd <dir>`, `popd` and `git -C <dir>`. A `cd` counts before `&&` and before `|| exit` or `|| return` (the line stops when it fails); before `;` or a new line it counts when its folder exists, else the step stays in the session folder; before `|` or `&`, or inside `( )`, backticks or `$( )`, it does not carry over. A folder given by a variable, a glob, `cd -` or `pushd +N` counts as the session folder. A folder that does not exist yet (`mkdir -p X && cd X && git init && git commit`) belongs to the repository around it, if any; outside any repository there is nothing to gate, and that holds for a session folder outside any repository too. When the session folder's repository, or a repository a step runs in (`cd <worktree> && git push`), has its own, different `tools/gates.py` (a worktree on another branch), the hook hands that repository to that copy, so its rules and facts always match. This works both ways: the copy that judges the session (run with `GATES_DELEGATED`) still hands each other repository of the line to that repository's copy; only a copy run with `GATES_ONLY` judges its one repository and hands nothing on, so a hand-off never loops. The copy's blocks, warnings and asks are passed on, each said once. Exit 0 counts only with no output or a JSON object with at most a text `systemMessage` and an `ask` with a reason; any other output (a deny, `decision: block`, `continue: false`, an ask without a reason, text that is not JSON) or exit code blocks.
- **Time.** The hook's own checks and every hand-off share one budget of 90 seconds from the start of the hook; a copy it runs gets the time that is left (`GATES_DEADLINE`). When the time runs out the hook blocks (exit 2). The timeout in `.claude/settings.json` is 120 seconds, because Claude Code goes on through its normal permission flow when a hook times out.
- **A push or tag after a command that may move `HEAD`.** The stamp the hook checks is for the tree from before such a command, and the hook cannot know what it brings. Every git step before a `git push`, `git tag`, `gh release create` or a guessed push in the same repository and line must be on an allow list: `status`, `log`, `show`, `diff`, `add`, `stage`, `commit`, `push`, `fetch`, `stash`, `config`, `remote`, `rev-parse`, `ls-files`, `ls-tree`, `grep`, `blame`, `describe`, `shortlog`, `branch`, `tag`, `notes`, `worktree`, `help`, `version`, `restore`, `mv`, `rm`, `apply`, or any git command with `--abort`, `--quit`, `--dry-run`, `--help` or `-h`. Any other git subcommand (`pull`, `merge`, `rebase`, `cherry-pick`, `revert`, `am`, `reset`, `checkout`, `switch`, `update-ref`, an unknown one; `merge --squash` and `cherry-pick -n` too), `gh pr merge`, `gh pr checkout`, `gh repo sync` and git behind a command the hook does not read (`timeout 60 git pull`, `eval 'git pull'`) count as a move. Commands that name neither git nor gh do not. When a move comes first and the rules and the stamp pass, the hook asks instead of allowing: it prints a `PreToolUse` JSON object with `permissionDecision` `ask` and a reason that names the command (`This push follows git switch in the same command ...`) and the push or tag, so a person approves or declines. It asks only when the session shows the question to a person: `permission_mode` is `default`, `acceptEdits`, `plan` or `auto`, and the call is not from a subagent (the input has no `agent_id`). In any other case (`bypassPermissions`, `dontAsk`, no mode, a subagent) it blocks with the same reason, because an ask could be approved or denied without a person. A deny from a rule or a stale stamp is never turned into an ask. The way out is to run the pull, then `make verify`, then the push as separate commands.
- **Limits of the hook** (tracked in #458). It does not catch a shape the text does not show: a variable or an alias that holds the command, a script that runs git, or a git alias. It does not judge the commits that `git merge`, `cherry-pick`, `revert`, `rebase`, `pull` and `am` make by themselves (a push or tag after one of them asks, see above). A `$( )` in the body of a heredoc with an unquoted delimiter is not read. The other limits block more than they must: a `-c` option that runs nothing (`grep -c "git push" notes.txt`) and an unquoted mention after another command (`echo git push`) make a guess; a shell named on the same line as a heredoc it does not read makes the hook read that body as commands; `--dry-run` and `--help` are judged like the real command; a git subcommand that keeps `HEAD` but is not on the allow list (`git update-index`, `git read-tree`) asks before a push in the same line. The `gates` CI job checks every pull request whatever the hook saw.
- **Roles.** `.claude/agents/verifier.md` runs `make verify` and reports; `.claude/agents/reviewer.md` reviews a change against its specs. Neither can edit files.
- **A false block** is fixed in the rule and its test, never bypassed.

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

Addon authors can record their own calls with CTProbe and `-o` ([Record what your addon needs](offline-and-recordings.md#record-what-your-addon-needs)). This section documents maintaining CheckThat's bundled `tools/recordings/<client>.json` files.

In a CheckThat checkout, `.venv/bin/python tools/ct.py recordings --src <CTProbe.lua>` writes `tools/recordings/<client>.json` directly (determining `era` or `forever` from the recorded `GetBuildInfo()`). It strips character level, specialization, and unique IDs from item links, blanks auction bidder/seller fields, and drops calls that errored, took `nil` arguments, targeted `player`, returned functions or truncated tables (>32 keys or depth >3), or were recorded by type only. A test verifies no committed recording names a character or realm.

### Harvesting game data (levels 8 and 9)

CTProbe harvests static game data that is identical for every player:

- `/ctp harvest maps` and `/ctp harvest spells <first> <last>` (v13, #373) record the map tree and spell names and icons.
- `/ctp harvest items <first> <last>` (v15, expanded in v17) requests uncached items, waits up to 3 seconds for pending responses, and records static item fields (return count, nil positions, family, stats, spell, usability, set, keystone flag, and `GetItemInfoInstant` fallback rows).
- `/ctp harvest atlases`, `traits`, `itemclasses`, `spellflags <first> <last>`, and `/ctp measure widgets` (v17) record atlases, static talent trees, item class names, spell flags, and widget defaults.
- `/ctp collect` (v17, partitioned in v18) runs the full session in bounded parts that each stop for `/reload`. Forever item scans pace to 20 requests per frame. Since v18, harvested rows pack into JSON strings; `ct recordings` reads both v18 strings and v17 tables.

`ct.py recordings --src <CTProbe.lua>` writes `tools/recordings/<client>-maps.json`, `-spells.json`, `-items.json`, `-atlases.json`, `-traits.json`, `-itemclasses.json`, `-spellflags.json`, and `-widgets.json` (`format` 1). It copies only named static fields, so ranks, loadouts, config names, GUIDs, and free text never enter a file. Run it once per client build and check file sizes before a pull request. Regenerate `tools/ctprobe/CTProbe/AtlasNames.lua` with `tools/ctprobe/gen_atlas_names.py` when Blizzard's UI source changes. Follow the session script in [`tools/ctprobe/README.md`](../tools/ctprobe/README.md).

### Measure return values (level 9)

`/ctp values` (CTProbe v16) records read-only game function returns on a tester's character for APIs that still use typed defaults or chosen values. `VALUE_NAMES` in `tools/ctprobe/CTProbe/CTProbe.lua` fixes the function list: unmodeled `api` and `cApi` names used by 3 or more addon families in `tools/clients/usage.json` that only read (`Get`, `Is`, `Has`, `Can`, `Num`, `Find`, `Should`, `Does`, `Are`, `Unit`) and never expose player text. To rebuild it, run `python3 tools/coverage.py` and filter `build/coverage/<client>.json`; `tests/test_ctprobe.lua` checks that the list holds only reads.

After `/reload`, run `ct.py values --src <CTProbe.lua>` to update `tools/clients/measured-values.json`. It rejects unlisted functions or argument templates, keeps numbers, booleans, and tables of them, and redacts any string absent from the client's census, harvests, enum tokens, color codes, game asset paths, or the GUID placeholder. A second import keeps the record with more returns per template. At level 9, `tests/fake_measured.lua` reads this file and `tools/coverage_probe.lua` counts those answers as measured. Run `python3 tools/coverage.py` after an import and review the diff for unexpected strings before opening a pull request.

### Rank the game API by addon use and measure coverage (level 9)

Three maintainer tools decide what the fake client models next. None runs in a player's game, and none runs addon code.

- `python3 tools/corpus_scan.py fetch` downloads the pinned public repositories of `tools/corpus.json` (each at a commit; only `.lua`, `.xml`, `.toc` and `.pkgmeta` files) to `build/corpus`. `python3 tools/corpus_scan.py scan` reads that source statically and writes `tools/clients/usage.json`: for each game-defined name (API functions, `C_` namespaces, widget methods, frames, events, templates, enums and helpers, matched against the client slices) the number of addon families that use it. Addon code and addon names are never written. `scan --local <AddOns folder> --out build/usage-local.json` ranks a folder of your own instead and stays local.
- `python3 tools/coverage.py [--client era|forever] [--top N]` asks the newest fake client (through `tools/coverage_probe.lua`, `luajit tools/coverage_probe.lua <client> <names file>`) how it answers each ranked name and sorts it into modeled, measured, defaulted (chosen or typed), stub (answers nothing) or missing. It prints the share answered, weighted by use, the top names still uncovered and the change since the last run. It writes `build/coverage/<client>.json`; the previous file is the baseline.
- `luajit tools/function_returns.lua era=<dir> forever=<dir>` reads the `Blizzard_APIDocumentationGenerated` folder of each wow-ui-source branch and writes `tools/clients/function-returns.json`, the documented return types (and, in the optional `arrays` key, which table returns are lists) of the game functions that level 9's typed defaults (`tests/fake_typed.lua`) answer. `tools/templates_from_source.lua` writes `tools/clients/templates.json` the same way; its entries marked `"since": 9` are the templates level 9 added, and a level 8 entry whose source has more children carries the new definition under `"v9"`.

- `tools/clients/undocumented-returns.json` holds signatures of the most-used globals missing from generated documentation (the `"undocumented"` category in `tools/coverage.py`) for level 9 typed defaults. Entries were collected on 2026-12-05 from warcraft.wiki.gg `API <Name>` pages until remaining undocumented calls fell under 2% of total usage. Each entry has `{ returns = [[name, type, nilable]], args = [[name, type]], wiki = "<page title>" }`; `lookup` marks ID-based lookups. Returns marked `?`, documented as nilable, or returning links, textures, or item IDs are nilable (when the first return is nilable, all are). Hand-written entries derived from Blizzard UI call sites carry `"source": "hand"` and either `wiki` or `blizzard` (`flavor:file:line`). Verify the wiki page by hand when adding new entries.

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

### One collection per client (CTProbe v19)

Every guessed fact is a gap in `tools/ctprobe/gaps.json` (#424). A line of `docs/contracts.md`, or a comment in `tests/harness.lua` or `tests/fake_*.lua`, that says a fact is chosen, guessed or unmeasured names its gap as `(gap U1)`; `tools/test_ctprobe_gaps.py` fails otherwise. To add a gap, append it to `gaps.json` (category A idle, B setup step, C fresh character, D import only, X with the reason an addon cannot measure it), run `python3 tools/ctprobe/gen_gap_list.py`, and add a reader to one of the `tools/ctprobe/CTProbe/Gaps*.lua` files; a scene reader also needs a simulation in `tests/ctprobe_gaps_sims/`. Ask the tester for a session only when the dry run (`tests/test_ctprobe_gaps.lua`) and the readiness report show every gap covered. The sessions are `plans/collect-session.yaml` (once per client), `plans/collect-fresh.yaml` (a new level 1 character), `plans/collect-checks.yaml` and `plans/collect-v20.yaml` (three gaps read again with CTProbe v20). Then `ct gaps --src <CTProbe.lua>` merges the readings into `tools/clients/measured-gaps.json`; the fake client and `docs/contracts.md` move each gap from chosen to measured.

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
