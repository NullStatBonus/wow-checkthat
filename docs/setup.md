# CheckThat — Set up the tools

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

**Visual testing** · [Setup and Playwright MCP commands](visual-setup.md) (Claude Code, Codex, and Antigravity).

The CheckThat command-line tools (`ct`) run on macOS, Linux, and Windows. You only need them to write tests, validate and compile plans, and collect reports. Players who only run plans in WoW do not need any of these tools.

Run `ct doctor --tools` to identify the toolkit on your path. Use the examples and [integration contract](agent-integration.md#current-contract) that came with that version. The first line names the version and its source commit, such as `1.9.0+36e86780ed2e`. Copy it into a bug report: two toolkits with the same version can come from different commits. `.modified` means that the files differed from that commit. An older toolkit says `source commit unknown`. A development checkout can include commands that the latest published download lacks.

For a first test use the [Quick Start](getting-started.md). Offline tests run at level 11 by default and need Blizzard's UI code once per game version: run `ct setup --ui-source` with LuaJIT, Git, and network access after setup ([Run Blizzard's own UI Lua](offline-and-recordings.md#run-blizzards-own-ui-lua-optional)), or use `level = 9` (`CT_TEST_LEVEL=9`) without it.

## What you need

| What you want to run | Required tools |
| --- | --- |
| `validate`, `compile`, `lines`, `decode`, `from-md`, `sv2json`, `collect`, `doctor`, `status`, `report`, `show`, `diff`, `trend`, `import-results`, `recordings --src`, `slots`, `coverage` (source only) | Python 3.9 or newer, with PyYAML and jsonschema |
| `init`, `test`, `check`, `check-plan`, `verify-addon`, `offline`, `replay`, `replay-flow`, `drift`, `capture-drift`, `mutate`, `recordings --suggest`, `coverage --harness`, `setup --ui-source` | Python 3.9+, PyYAML, jsonschema, and **LuaJIT** (plus **Git** once for `ct setup --ui-source` at default level 11; use `level = 9` without it) |
| `ct test --render` | Python and LuaJIT. Open the saved HTML in a browser. |
| `ct check-plan --visual` | Python, LuaJIT, Node.js, Playwright and Chromium. [Run the first browser check](visual-setup.md). |
| `browse` | Python 3.9+, PyYAML, jsonschema, and **Textual** (`requirements-tui.txt`); no LuaJIT or browser needed |
| `make test`, `make check` (CheckThat contributors) | Python, LuaJIT, and `make` (macOS, Linux, or WSL on Windows) |

## 1. Install Python 3, LuaJIT, and Git

Install Python 3, LuaJIT, and Git (needed once by `ct setup --ui-source` for default level 11 tests) using your system's package manager:

- **macOS:**
  ```sh
  brew install python luajit git
  ```
  (Xcode Command Line Tools also provide `python3` and `git`.)
- **Linux (Debian / Ubuntu):**
  ```sh
  sudo apt install python3 python3-venv luajit git
  ```
  (Use your distribution's package manager elsewhere.)
- **Windows (PowerShell):**
  ```powershell
  winget install Python.Python.3.12 Git.Git
  scoop install luajit
  ```
  You can also install Python from python.org and tick **Add python.exe to PATH**. Open a new PowerShell window afterwards and confirm `py --version` prints a version.

## 2. Install the CheckThat tools

Pick one of the three options below. You do not need a git checkout unless you choose Option C.

### Option A: Toolkit zip (any editor or coding agent)

1. Download `CheckThat-toolkit-<version>.zip` from a CheckThat GitHub release.
2. Unzip it into your coding agent's skills folder—`~/.claude/skills` for Claude Code, `~/.codex/skills` for Codex, `~/.gemini/config/skills` for Antigravity (`agy`), or any tools folder you prefer (for example `~/tools/checkthat` on macOS/Linux or `$HOME\tools\checkthat` on Windows). It contains `ct-test-plan/`, `ct-verify/` and `ct-write-tests/` side by side.
3. Run the one-time Python setup (replace `<skills-dir>` with the folder where you unzipped it):

   - **macOS / Linux:**
     ```sh
     python3 "<skills-dir>/ct-test-plan/ct/tools/ct.py" setup
     ```
   - **Windows (PowerShell):**
     ```powershell
     py "<skills-dir>\ct-test-plan\ct\tools\ct.py" setup
     ```

   This creates a per-user Python environment with PyYAML and jsonschema at `~/.local/share/checkthat/venv` (macOS/Linux) or `%LOCALAPPDATA%\checkthat\venv` (Windows). Later toolkit updates keep this environment.

### Option B: Claude Code plugin

1. Install the plugin from the marketplace:
   ```sh
   claude plugin marketplace add NullStatBonus/wow-checkthat
   claude plugin install checkthat@checkthat
   ```
   (Or run `/plugin install checkthat@checkthat` inside a Claude Code session.) The plugin provides `/checkthat:plan`, `/checkthat:verify`, and `/checkthat:write-tests`.
2. Run the one-time Python setup (replace `<version>` with the installed version folder under the plugin cache):

   - **macOS / Linux:**
     ```sh
     python3 ~/.claude/plugins/cache/checkthat/checkthat/<version>/skills/plan/ct/tools/ct.py setup
     ```
   - **Windows (PowerShell):**
     ```powershell
     py "$env:USERPROFILE\.claude\plugins\cache\checkthat\checkthat\<version>\skills\plan\ct\tools\ct.py" setup
     ```

   > **Plugin updates & `PATH`:** When Claude Code updates the plugin, `<version>` in the cache path changes. Re-link `ct` (Step 3) to the new `<version>` folder after updating, or keep a checkout/toolkit zip for a stable `PATH` entry.

### Option C: From a CheckThat checkout

Run these commands inside the CheckThat repository folder:

- **macOS / Linux:**
  ```sh
  python3 -m venv .venv
  .venv/bin/python -m pip install -r requirements.txt
  ```
- **Windows (PowerShell):**
  ```powershell
  py -m venv .venv
  .venv\Scripts\python -m pip install -r requirements.txt
  ```

To also install the coding-agent skills and link `ct` from a checkout (macOS/Linux), run `make install-skill BIN_DIR=$HOME/bin` (see [Coding-agent skills](skills.md#install)).

## 3. Put `ct` on your `PATH`

The rest of the documentation writes `ct <command>`. That refers to CheckThat's launcher script:

- **macOS / Linux:** `tools/ct`
- **Windows:** `tools\ct.cmd`

Both launchers automatically pick the right Python environment (a skill's private `.venv`, a checkout's `.venv`, the per-user environment created by `setup`, or system Python).

Find the `<tools-dir>` folder from your install:

- Toolkit zip: `<skills-dir>/ct-test-plan/ct/tools`
- Claude Code plugin: `~/.claude/plugins/cache/checkthat/checkthat/<version>/skills/plan/ct/tools`
- Checkout: `<checkthat-repo>/tools`

Make `ct` available from any folder:

- **macOS / Linux:** link `ct` into a folder on your `PATH` (such as `~/.local/bin`):
  ```sh
  chmod +x "<tools-dir>/ct"
  mkdir -p "$HOME/.local/bin"
  ln -sf "<tools-dir>/ct" "$HOME/.local/bin/ct"
  ```
  If `~/.local/bin` is not on your `PATH` yet, add this line to `~/.zshrc` (macOS) or `~/.bashrc` (Linux), then open a new terminal:
  ```sh
  export PATH="$HOME/.local/bin:$PATH"
  ```
- **Windows (PowerShell):** add `<tools-dir>` to your user `PATH` permanently, then open a new PowerShell window:
  ```powershell
  $toolsDir = "<tools-dir>"
  $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
  if ($userPath -notlike "*$toolsDir*") {
      [Environment]::SetEnvironmentVariable("Path", "$userPath;$toolsDir", "User")
  }
  ```

> **Installed copy note:** When you run `ct collect`, `ct status`, or `ct report` from a toolkit zip or plugin, always pass `--dest evidence` (a folder in your own workspace). Updating the zip or plugin replaces its own folder and would wipe evidence saved inside it.

### Optional: install Textual for `ct browse`

`ct browse` opens an interactive terminal viewer and requires Textual, which `ct setup` does not install by default.

- **macOS / Linux (per-user venv):**
  ```sh
  ~/.local/share/checkthat/venv/bin/python -m pip install textual
  ```
- **Windows PowerShell (per-user venv):**
  ```powershell
  & "$env:LOCALAPPDATA\checkthat\venv\Scripts\python.exe" -m pip install textual
  ```
- **Checkout:** install `-r requirements-tui.txt` into `.venv`.

## 4. Verify your installation

Run:

```sh
ct doctor --tools
```

`ct doctor --tools` checks only Python, `PyYAML`, `jsonschema`, and `luajit`. It does not read WoW saved variables and exits `0` when all tools are ready.

A passing check looks like:

```text
tools: CheckThat <version> at <path>
  python: <path to python>
  Python packages: PyYAML and jsonschema found
  luajit: <path to luajit>
```

`ct doctor --tools` also reports whether Blizzard's UI code for offline levels 10 and 11 is ready. Run `ct setup --ui-source` once (needs LuaJIT, Git, and network access) to download and verify it for both clients ([Run Blizzard's own UI Lua](offline-and-recordings.md#run-blizzards-own-ui-lua-optional)).

### `ct doctor` vs `ct doctor --tools`

Running `ct doctor` without `--tools` checks **both** your WoW saved variables and your tools. Its exit code reflects whether `ct collect` would find saved-variables files right now:

- **Before your first in-game run**, `ct doctor` prints `result: collect would find nothing` and **exits `1`**, even when Python and LuaJIT are ready. That is expected.
- Use `ct doctor --tools` to verify your local tool setup, and use `ct doctor` (optionally with `--plan <plan.yaml>`) to diagnose why `ct collect` cannot find your saved variables.

## Point CheckThat at your WoW folder

After you run a plan in WoW, type `/reload` or log out so the game writes its saved variables to disk. Then run:

```sh
ct collect --plan <plan.yaml> --dest evidence
```

With no flags, `ct collect` searches the default WoW install locations automatically:

- **macOS:** `/Applications/World of Warcraft`
- **Windows:** `C:\Program Files (x86)\World of Warcraft`, `C:\Program Files\World of Warcraft`, and the same paths on `D:\`
- **Linux:** the default Wine (`~/.wine/...`) and Lutris (`~/Games/world-of-warcraft/...`) prefixes

If your game is installed somewhere else, pass `--wow` once:

```sh
ct collect --wow "/path/to/World of Warcraft" --plan <plan.yaml> --dest evidence
```

Or save `CT_WOW` in `.ct.env` (in the folder you run `ct` from; git-ignore it), in the file `CT_ENV` names, or in `~/.checkthat.env` so every command uses it automatically:

```sh
# .ct.env or ~/.checkthat.env
CT_WOW=/path/to/World of Warcraft
```

On Windows, write the Windows path (for example `CT_WOW=E:\Games\World of Warcraft`).

### If WoW is on another computer

Copy `_classic_era_/WTF`, `_forever_/WTF`, and their `Screenshots` folders to the machine with the tools, keeping the same folder names, and point `--wow` or `CT_WOW` at the parent folder. A network mount of the game folder works the same way. If screenshots fail to match on a network mount, see [Screenshots](harvesting.md#screenshots).

## Environment variables and `.ct.env`

`ct` reads `KEY=VALUE` lines from `$CT_ENV`, `.ct.env` in your current working directory (keep `.ct.env` git-ignored), and `~/.checkthat.env`, in that order. Existing shell environment variables override files, and CLI flags override both.

| Variable | What it controls | Default |
| --- | --- | --- |
| `CT_ENV` | Extra env file loaded before `.ct.env` and `~/.checkthat.env`. | Unset |
| `CT_WOW` | WoW install folder (`_classic_era_` and `_forever_`; same as `--wow`). | Auto-detected |
| `CT_WTF` | Single `WTF` folder (same as `--src`). | Unset |
| `CT_SHOTS` | Screenshots folder (same as `--shots`). | `<client>/Screenshots` |
| `CT_UI_SOURCE_ERA` | Local Classic Era Blizzard UI source checkout for `--ui-source` / level 9+. | Managed cache |
| `CT_UI_SOURCE_FOREVER` | Local WoW Forever Blizzard UI source checkout for `--ui-source` / level 9+. | Managed cache |
| `CT_UI_CACHE` | Directory where `ct setup --ui-source` stores downloaded UI checkouts. | `~/.cache/checkthat/ui` (`%LOCALAPPDATA%\checkthat\ui`) |
| `CT_TEST_LEVEL` | Default offline level for `ct test` tests that omit `level` (`ct verify-addon` ignores it). | `11` |
| `CT_TEST_TIMEOUT` | Per-test timeout in seconds for `ct test`. | `300` |
| `CT_SLOTS` | Max concurrent test slots across runs on one machine, or `off` to disable. | Auto (disabled when `CI` is set) |
| `CT_SLOT_DIR` | Directory storing shared slot lock files. | User cache/runtime dir |
| `CT_ZYGOTE` | Set to `0` to disable the macOS/Linux prepared-client runner and use older fork sharing. | `1` (enabled) |
| `CT_ZYGOTE_SLOTS` | Clean client slots pre-warmed per zygote (`1` or `2`). | Auto (`1` or `2` by reload count) |
| `CT_FORK` | Set to `0` for fresh addon load per test; `1` forces legacy sharing across uncomparable state. | Auto |
| `CT_CACHE` | Set to `0` to disable the `bin-v1` binary cache. | `1` (enabled) |
| `CT_CACHE_DIR` | Custom directory for `bin-v1` cache (not auto-pruned after 14 days). | `~/.cache/checkthat/bin-v1` (`%LOCALAPPDATA%\checkthat\bin-v1`) |
| `CT_CASCLIB` | Absolute path to the ANSI CascLib 3 shared library for `ct test --wow` / `ct check-plan --wow`. | Auto-detected |
| `CT_FRESH_CONTROLS` | Set to `1` to rerun the cached toolkit self-test in `ct check-plan` and `ct verify-addon`. | `0` (cached) |
