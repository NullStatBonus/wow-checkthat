# CheckThat — Publishing

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Releases are built by [BigWigsMods/packager](https://github.com/BigWigsMods/packager) from `.github/workflows/release.yml` and uploaded to CurseForge and Wago, plus a GitHub release.

## One-time setup

1. Create the addon project on each site and note its ID.
2. Add the IDs to both TOC files, `CheckThat/CheckThat_Vanilla.toc` and `CheckThat/CheckThat_Camelot.toc`:

   ```
   ## X-Curse-Project-ID: <CurseForge project ID>
   ## X-Wago-ID: <Wago project ID>
   ```

   The packager skips any site whose ID is missing.
3. Add these repository secrets (Settings > Secrets and variables > Actions): `CF_API_TOKEN`, `WAGO_API_TOKEN`. `GITHUB_TOKEN` is provided by GitHub and is passed to the packager as `GITHUB_OAUTH`.
4. Pick MIT as the license on each site. The repository's `LICENSE` ships inside the package; Ace3, LibDeflate, and LibThatThat keep their own license files under `CheckThat/Libs/`.

## Releasing

1. Archive the change and bump `## Version:` in both TOC files (see `AGENTS.md`), set `checkthat:` in `docs/agent-integration.md` to the same version, and add a `## X.Y.Z` section to `CHANGELOG.md`.
2. Commit, then tag the commit `vX.Y.Z` (the version without the `v` must equal the TOC version) and push the tag.
3. The workflow refuses a tag that is not on `main`. It runs `make test` and `make check`, and checks the tag against both TOC versions with `sh tools/check-version.sh "$GITHUB_REF_NAME"`. It builds the plugin and the toolkit and checks them with `claude plugin validate` (the CLI version is pinned in the workflow: raise it on purpose). Then it packages and uploads to CurseForge and Wago, creates the GitHub release with the addon zip, attaches the toolkit zip, and commits the plugin to the `plugin` branch last. A failed test or check stops the run before anything is published. A failed toolkit validation holds back only the toolkit zip and the plugin: the addon release goes on.

## Listing page

Upload screenshots on CurseForge and Wago with the text from `docs/listing.md`: the checklist card on a step with live checks, the Categories window (`/ct tracker`), the plan-ready start screen with category checkboxes, the import window with the Choose a plan list, and the settings Home window (with Past runs). The listing banner, workflow diagram, and CLI preview live in `docs/images/` (`banner.png`, `workflow.png`, `cli-preview.png`, with editable SVG sources for the diagrams) and are embedded in `docs/listing.md`. Use the tags Development, Utility and Testing where the site offers them.

## How the package is laid out

- The addon lives in `CheckThat/` inside the repository, so `.pkgmeta` moves it to the top of the zip and ignores everything else (tests, tools, docs, openspec, captures, screenshots and the root notices and requirement files). Only `LICENSE` and `CHANGELOG.md` ship from the repository root. The Ace3, LibDeflate, and LibThatThat license files (`LICENSE-Ace3.txt`, `LibDeflate/LICENSE.txt`, `LibThatThat-1.0/LICENSE`) ship inside `CheckThat/Libs`; `THIRD_PARTY.md` only points to them. `tools/test_ct.py` fails when a new top-level file is neither listed in `ignore` nor one of those two.
- The Ace3, LibDeflate, and LibThatThat libraries are committed under `CheckThat/Libs`, so no externals are fetched (`tools/check_ltt.py` verifies LibThatThat checksums).
- The packager treats `CheckThat_Camelot.toc` as the WoW Forever TOC (its name for the Forever client) and `CheckThat_Vanilla.toc` as Classic Era. A TOC named `_Forever` would not be recognized, so Forever would not be offered as a game version.
- Both TOCs list the same files in the same order (`tools/check-tocs-match.sh`).
- `CHANGELOG.md` is used as the changelog on every site (`manual-changelog` in `.pkgmeta`).

## Developer toolkit

The skills and the plan tools ship outside the addon package, in two forms:

- **Claude Code plugin.** `.claude-plugin/marketplace.json` on `main` names the `checkthat` plugin with the `plugin` branch as its source. Each publish adds one commit to that branch with the built plugin (`checkthat <version>`). The plugin version is the addon version plus the commit it was built from (`1.0.0+3f9c2a1b7d4e`), so Claude Code sees every publish as an update. The branch is never force-pushed, so an earlier version stays reachable. The workflow creates the branch on the first release.
- **Toolkit zip.** `CheckThat-toolkit-<version>.zip` on the GitHub release holds `ct-test-plan`, `ct-verify` and `ct-write-tests` for any agent.

### Build the plugin and the toolkit

`make build-plugin` builds the Claude Code plugin in `build/plugin/` (`PLUGIN_DIR=<dir>` changes the target) with all three skills (`plan`, `verify`, `write-tests`), the plan tools, and the version stamp. `make build-toolkit` builds the toolkit zip as `build/CheckThat-toolkit-<version>.zip` (`TOOLKIT_DIR=<dir>` changes the folder, and the zip goes beside it). `make install-skill`, `make build-plugin`, and `make build-toolkit` copy the bundle with one script (`tools/bundle.py`), so all three hold the same files.

CI and release jobs install the same checksum-pinned Linux conftest before the test suite so the Rego holdouts run before publication. CI and release validation run RowCheck against both simulated clients from a fresh extraction of the toolkit ZIP. Run the same check locally after `make build-toolkit` with `.venv/bin/python tools/verify_toolkit.py build/CheckThat-toolkit-*.zip`. Supply exactly one trusted archive built from this checkout. If several versions exist, name the current ZIP explicitly.

The ZIP check compares the imported plan, required scenarios, event sources and complete seeded fault list against the checkout. The default archive check disables optional UI source trees, including paths set in local settings files. The ZIP also runs the bundled behavior probe against four recorded widget observations per client. These historical samples detect regressions across builds. They cannot supply current live evidence. Both clients must leave every live step unresolved in this offline run. The check clears the three generated files in `build/row-offline/` before each run and retains a fresh report for diagnosis even on failure.

CI and the Release workflow run the extracted pilot with both pinned Blizzard UI trees. Toolkit and plugin publication require both the default and pinned checks to pass. Reproduce the `pinned-ui` job with `make ui-source`, `make build-toolkit` and `CT_ENV=build/ui-source.env .venv/bin/python tools/verify_toolkit.py --ui-source build/CheckThat-toolkit-*.zip`. The `row-pinned` artifact contains the separate report with commit IDs and provider counts. This comparison checks the required scenarios and seeded controls. Widget samples stay isolated from source settings. Both offline reports leave live cards open.

The `row-offline` workflow artifact contains `build/row-offline/report.json` and, on success, the matching player guide and plan import. Inspect each client's scenario results, measured calls, seeded defects and outstanding live checks. A failed archive check holds back the toolkit and plugin. A tag can still publish the game addon. Full live verification requires [current client evidence](verification.md#verify-both-clients).

- Load the built plugin for one session with `claude --plugin-dir build/plugin`.
- Its commands are `/checkthat:plan`, `/checkthat:verify` and `/checkthat:write-tests`. The installed skills run as `/ct-test-plan`, `/ct-verify` and `/ct-write-tests`.
- `make test` builds both and runs `claude plugin validate` on the plugin and the marketplace when `claude` is installed.
- A tag, or a manual publish run with no tag, publishes both: the plugin to the `plugin` branch, which `.claude-plugin/marketplace.json` names, and the zip on the GitHub release.

### Verify the live RowCheck pilot

From a clean checkout of the candidate, prepare both UI trees and run the private comparison with both collected probes and the finished run evidence. Keep these inputs outside the release artifacts.

```sh
make ui-source
CT_ENV=build/ui-source.env .venv/bin/python tools/verify_candidate.py --dest <evidence-dir> --probe <era-CTProbe.lua> --probe <forever-CTProbe.lua>
```

For a claim about the candidate writer version, add `--require-current-writers`. The command then emits no success report unless each client has a complete matching run saved by this CheckThat version. In either mode, `currentWriterEvidence` identifies that condition per client and across both. A report with `verified=true` and `currentWriterEvidence=false` includes a historical comparison for at least one client. The writer identifies the version that last saved the run. A newer version can end a run after an upgrade. You cannot infer the version that recorded each card from this check or from the attempt's format revision. No writer version proves which files were installed.

The command extracts the committed Git tree into a new folder and launches the two-client verification there. Before reading private evidence, it runs `luajit tests/run.lua _calibration.lua` with packaged providers. Every required measurement group must be read for each client and all calibration assertions must pass. The gate also requires both clients to replay current argument samples for 24 read-only queries across the two builds. It compares return counts with recorded answers disabled in the harness. It also checks individual fields for idle queries, unknown boolean settings and expansion caps. The idle fixture has a pet on Era and no pet on Forever. This checks the recorded cases only. It accepts no previous report. A failed or incomplete run emits no success JSON. Use [the private verification guide](verification.md#verify-both-clients) to review unresolved checks.

The release checks require the current report format. A probe conflict, a failed check or a missing event result blocks approval even if the summary says the scenario passed. Each step needs a finished match on the current build. Older plans, versions and builds may remain in the history. Missing results, unknown statuses and unresolved observations block the claim.

After the live comparison succeeds, the gate runs the same candidate again with both pinned Blizzard UI trees and no private input arguments. Both modes must pass the same plan, scenarios and seeded controls. The first report must omit UI provider counts and pins and mark source comparison skipped. The second must include positive provider counts for both the pilot and controls. Any reported UI commits must agree with the verified client pins. The second run supplies no live credit. The `pinnedUI` summary gives each client's UI commit, minimum provider counts for the pilot and clean controls, and detected and expected faults. If either run fails, the gate emits no success JSON.

Only retain stdout from a successful invocation on a trusted runner. Compare its `tree` with `git rev-parse 'HEAD^{tree}'` on the release candidate. The result identifies the CheckThat version, RowCheck version, plan digest, client builds and verified counts. A copied JSON file alone cannot prove who generated it. The tree and `checkThat` identify the candidate used for offline comparison. Each client needs a single finished run covering all four RowCheck steps. Check `completeRunWriters` for the CheckThat versions that saved those runs. The gate rejects `unknown` writers, writers newer than the candidate and non-integer counts. A valid earlier writer identifies a historical comparison only. The in-game exports identify the addon by version and the plan by digest. They do not record a hash of the installed files. This pilot does not certify other addons. Ordinary tag publication stays independent of the private comparison.

For each client, compare `scenarios` exercised with `required` and seeded defects `detected` with `expected`. The summary counts unresolved live steps, unmodeled stub names and typed default names separately. All three must be zero. Under `measuredCalls`, `apis` counts distinct API names. `exact` and `derived` count simulator answers from current measurements across addon tests and plan checks. Zero means these checks used no measured answers. Modeled behavior and the separate calibration suite do not add to those counts. The gate also compares each client's `measurementInventory` with the checkout. This counts all bundled API templates by build, including unused recordings. An API with both current and older recordings counts under `someCurrent`.

**Without a tag.** A change to the tools or skills alone gets no version bump and no tag. To publish it, run the Release workflow by hand on `main` (Actions, Release, Run workflow) and tick `publish`. It runs the tests, builds and validates the plugin and the toolkit, replaces the toolkit zip on the release of the current version, then commits the plugin to the `plugin` branch. When that release does not exist yet (a version bump that is not tagged), the run fails before the plugin is published. A manual run never packages the addon or creates a release, even when it runs from a tag. Without `publish` it is a dry run: it uploads both as the `developer-toolkit` workflow artifact and publishes nothing.

`tools/publish_plugin.sh` makes the plugin commit. It publishes nothing when the commit is not on `main`, when the branch already holds tools from a newer commit, or when only the version changed. When another run pushed first, it retries on top of that push.

`.claude-plugin` is in the `.pkgmeta` ignore list, so it never ships in the addon zip.
