# CheckThat — Architecture

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

A map of how CheckThat's in-game addon, offline fake-client simulator, CLI tools, browser preview, and quality gates fit together. For setup, conventions, and pull request checks, see [Contributing](../CONTRIBUTING.md). For release and calibration workflows, see [Maintain CheckThat](maintaining.md).

## End-to-end data flow

```text
  In-game calibration (optional)              Author addon & plans
  ------------------------------              --------------------
  WoW + CTProbe / CTJournal                   MyAddon/ (TOC + Lua + XML)
        |                                       |-- tests/test_*.lua
        v                                       `-- plans/*.yaml (ct: 1 or 2)
  tools/clients/{era,forever}.json                    |
  tools/events/{era,forever}.json                     |
  tools/recordings/{era,forever}.json                 v
        |                                 +------------------------+
        +-------------------------------->|  tools/ct.py (Python)  |
                                          +------------------------+
                                             |         |         |
                 +---------------------------+         |         +---------------------------+
                 v                                     v                                     v
     Offline Lua & UI tests                Browser visual gate                   In-game runner (/ct)
     ----------------------                -------------------                   --------------------
     tools/addon_test.lua                  tools/visual/capture.lua              ct compile -> !CT1! string
     tools/ct_zygote.lua                   tools/visual/                         WoW /ct import & /ct
     tools/entry_runner.lua                Playwright + Chromium                 CheckThat/ (Addon)
     tests/harness.lua                                                           /reload -> CheckThatDB
     tests/fake_*.lua (277 modules)                                              ct collect -> evidence/runs/
     + Blizzard UI Lua (levels 10-11)                                            ct report / diff / drift
```

## 1. In-game addon (`CheckThat/`)

The shipped WoW addon lives under `CheckThat/`. Both `CheckThat/CheckThat_Vanilla.toc` (Classic Era) and `CheckThat/CheckThat_Camelot.toc` (WoW Forever) list the exact same files in the same load order, enforced by `make check`.

| Layer | Folder | Responsibility & boundary |
| --- | --- | --- |
| **Libraries** | `CheckThat/Libs/` | Pinned Ace3 subset (`LibStub`, `CallbackHandler-1.0`, `AceAddon-3.0`, `AceEvent-3.0`, `AceDB-3.0`, `AceConsole-3.0`, `AceConfigRegistry-3.0`), `LibThatThat-1.0` (pinned by SHA256 in `tools/check_ltt.py`), and patched `LibDeflate` (decompression size limit). Loaded first via `embeds.xml`. |
| **Locales** | `CheckThat/Locales/` | `enUS.lua` defines `ns.L` with an English fallback metatable. Every player-facing string is a whole sentence `L["..."]` checked by `tests/test_locale.lua`. |
| **Game boundary** | `CheckThat/Core/Adapter.lua` | The **only** file outside `UI/` and `Debug/` allowed to read WoW globals. Every call is guarded with `pcall` and `issecretvalue`, returning `nil` when missing or secret. Exposes `Adapter.Env()` to `Model/`. |
| **Plain-Lua model** | `CheckThat/Model/` | Pure Lua 5.1 modules runnable under LuaJIT without WoW: `Json`, `Codec` (`!CT1!`), `Plan`, `Pattern`, `Evidence`, `Facts`, `Entries`, `RunEvents`, `Errors`, `Blocked`, `Run`, `Census`, `BuiltIn`, and `App`. Never touches game globals (`tests/test_layers.lua`). |
| **Lifecycle & slash** | `CheckThat/Core/` | `Init`, `Defaults`, `Settings`, `Addon` (AceAddon/AceEvent wiring, `CheckThat` public global API), and `Slash` (`/ct` command dispatch). |
| **Diagnostics** | `CheckThat/Debug/` | `Log` (bounded debug log ring buffer) and `Export` (copyable `/ct log` report and `/ct export` dialog). |
| **Presentation** | `CheckThat/UI/`, `CheckThat/Options/` | `Card`, `Tracker`, `Picker`, `Review`, `Settings`, `Sound`, and `Options` (AceConfigRegistry-3.0 option tree). Host UI uses public `LibThatThat-1.0` controls rather than raw Blizzard or AceGUI widgets (`tools/check_ltt.py`). |

**Invariants:**
- No input automation: every protected action stays a real player click or keypress, and `/ct` never executes imported plan text as Lua.
- Backward compatibility: saved variables, `!CT1!` plans, and run records (`schema/run-results.schema.json`) change only by additive optional keys (`formatRev`) unless the major version (`ct`) rises.

## 2. Offline fake-client simulator (`tests/harness.lua` & `tests/fake_*.lua`)

The simulator runs addon TOCs under LuaJIT without launching WoW:

- **Harness core (`tests/harness.lua`):** Manages the sandboxed `_G`, Lua 5.1 syntax and hidden-global scanning (`tools/lua51_check.lua`), virtual clock, frame/region hierarchy, script dispatch, taint tracking (`issecurevariable`), combat lockdown, saved variables, and `/reload` serialization.
- **Measured client data (`tools/clients/`, `tools/events/`, `tools/recordings/`):** Per-client API surface slices, event payload arities, XML template metadata, widget return defaults, and CTProbe-recorded API answers for Classic Era and WoW Forever.
- **Modular subsystems (277 `tests/fake_*.lua` files):** Character state (`tests/fake_character.lua`, 81 areas), `C_*` namespace state (`tests/fake_capi.lua`, `tests/fake_capi_state.lua`, 113 areas), XML & stock templates (`tests/fake_xml.lua`, `tests/fake_stock.lua`), Blizzard Lua helpers (`tests/fake_blizzard.lua`), Blizzard UI source loader (`tests/fake_uisource.lua`), shared delayed server (`tests/fake_server.lua` + `tools/server-rules/`), and Forever secret values (`tests/fake_secret_frames.lua`).
- **Level progression (`1`–`11`):** Offline levels 1–9 are frozen contracts so older plans keep stable behavior. Level 10 requires local Blizzard UI Lua (`ct setup --ui-source`). Level 11 (the default for `ct test`) adds delayed shared-server replies, Forever dungeon unit secrecy, and stock window assumption attribution ([Offline levels, shared server, and secret values](offline-levels.md)).
- **Parallelism & caching:** `tools/ct_zygote.lua` and `tools/fork_tests.lua` warm one client process per client on macOS/Linux and fork tests copy-on-write with state fingerprinting. `tools/bin_cache.lua` caches decoded surfaces, templates, and compiled TOC chunks in `bin-v1`, while `tools/slots.py` coordinates concurrent CPU/memory slots across runs.

## 3. CLI, verification & browser pipeline (`tools/`)

- **`tools/ct.py`:** Unified CLI entry point (`ct` / `ct.cmd`) providing 30 stable author commands (`test`, `init`, `check`, `check-plan`, `verify-addon`, `mutate`, `validate`, `compile`, `offline`, `replay`, `replay-flow`, `lines`, `collect`, `report`, `diff`, `trend`, `drift`, `coverage`, `recordings`, `setup`, `doctor`, `slots`, and more) plus maintainer calibration subcommands.
- **Test runners (`tools/addon_test.lua`, `tools/entry_runner.lua`):** Load an addon's TOC(s), inject `ctx` test helpers, run `ct.test` suites or plan `offline:` blocks, track nil reads, empty calls, claim types, and confidence levels, and emit JSON/JUnit/text results.
- **Verification & mutation (`tools/verify_addon.py`, `tools/plan_check.py`, `tools/mutate.py`, `tools/coverage.py`):** Combine offline runs, seeded fault checks, required scenario manifests, plan route checks, mutation testing, and collected live evidence into structured reports.
- **Browser visual preview (`tools/visual/`):** Captures widget geometry, styling, clipping, paint, and interactive checkpoints into a self-contained HTML viewer (`ct test --render` / `--live`) or drives headless Chromium via Playwright (`ct check-plan --visual`).
- **Packaging (`tools/bundle.py`, `Makefile`):** Packages the same runtime into three distribution targets: the standalone toolkit zip (`make build-toolkit`), the Claude Code plugin (`make build-plugin`), and user-scope agent skills (`make install-skill`).

## 4. Schemas, specs, and quality gates

- **Schemas (`schema/`):** `test-plan.schema.json` (format 1), `test-plan-v2.schema.json` (format 2 with `visual` declarations), and `run-results.schema.json` (run records). Schemas are additive-only unless the major version rises (gate G7).
- **Specifications (`openspec/specs/`):** Authoritative behavior requirements checked against tests and plans.
- **Change gates (`policy/gates.rego`, `tools/gates.py`):** OPA/Conftest rules G0–G10 checking active OpenSpec changes, version/changelog sync, additive schemas, test coverage for addon code edits, and doc sync.
- **Static & provenance checks:** `make check` validates TOC parity, embeds, pinned `LibThatThat-1.0` checksums and public-control usage (`tools/check_ltt.py`), versions, and Lua 5.1 globals. `tools/test_ctprobe_gaps.py` ensures every chosen/guessed/unmeasured assumption in the simulator or contracts references a tracked ID in `tools/ctprobe/gaps.json`. `tools/coverage.py --check-base` prevents offline API coverage regressions.
