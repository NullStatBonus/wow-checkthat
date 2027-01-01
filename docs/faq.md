# CheckThat — FAQ & Troubleshooting

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **FAQ & Troubleshooting** · **[Changelog](../CHANGELOG.md)**

---

Looking for a specific error message or CLI fix (`ct doctor`, `ct test`, `ct offline`, nil-read reports, or stuck `unverified` steps)? See the dedicated [Troubleshooting guide](troubleshooting.md).

## For addon authors

- **Which WoW clients does CheckThat support?** **WoW Classic Era** (`era`, TOC interface `10000`–`15999`) and **WoW Forever** (`forever`, TOC interface `16000`–`19999`).
- **Do my testers need Python or LuaJIT?** No. Testers only install the CheckThat addon in WoW, paste a `!CT1!` plan string into `/ct import`, and `/reload` when finished. Only addon authors running `ct` CLI tools need Python and LuaJIT ([Set up the tools](setup.md)).
- **Do I need Blizzard's UI source to run `ct test`?** By default `ct test` runs offline level 11, which downloads Blizzard's UI code once per client via `ct setup --ui-source`. To run without it, set `level = 9` in tests or `CT_TEST_LEVEL=9` ([Offline levels](offline-levels.md)).
- **Which addon slash commands get Run buttons?** A plan can target any addon. Its slash commands get **Run** buttons only when that addon registered them in game or declared them with `CheckThat.Commands`. The start screen lists them and `/ct log` shows `Plan commands`. ([Details](authoring-plans.md#commands-of-the-addon-under-test))
- **How are addon versions tracked?** Each run saves the tested addon's TOC version when the game can tell it. `ct diff` and `ct trend --by target` show it.
- **Why did a log check stay unverified?** A step that checks a log with no saved position stays unverified; it never counts the whole log as new.
- **What happens with invalid or slow Lua patterns?** Import refuses a plan with an invalid Lua pattern. A log line that takes too long to match leaves its check unverified, and a very long log may show "still checking the log" briefly. ([Details](features.md#unit-test-checks))
- **Do I need BugGrabber or BugSack?** No, both are optional. CheckThat records Lua errors only while a run is open. With BugGrabber loaded, CheckThat reads BugGrabber's error counts instead of setting its own handler. Blocked and forbidden actions are recorded by CheckThat itself, so "no Lua error" checks give the same result with or without BugGrabber. Type `/ct checkerrors` in game to confirm CheckThat receives Lua errors ([Troubleshooting](troubleshooting.md#checkthat-did-not-receive-the-test-error)).

## For testers running a plan

### Saving runs, privacy & what plans can read

- **When are results saved?** Results are written to disk when the game reloads (`/reload`) or logs out.
- **What can an imported plan read?** A plan can read saved variables and globals of any addon, and a results string can include what they hold. The start screen lists the variables a plan reads, and `/ct log` shows them as `Plan reads`.
- **What is inside a results string?** Check a results string before sharing it: it includes your character and realm name, plus any captured log excerpts. ([Details](features.md#which-lines-decided-a-check))

### Categories, tracker & card UI

- **What happens when a plan has many categories?** A plan with more than 8 categories shows one overall bar on the card. Its start screen has a **Choose categories** button that opens a paged checklist, with All, None, and Start run. **Settings → Plans** pages its category list 24 at a time. Use `/ct tracker` to see each category.
- **What do the tracker colors mean?** Blue means untested (also while some steps have results). Yellow means partial or unverified. Red means fail, green means pass, and grey means all skipped. ([Details](features.md#categories-and-the-tracker))
- **Why is a title cut off with `...`?** A long plan or step title ends with `...` and shows in full when you hover over it.
- **Can I use key bindings for verdicts?** Yes. Pass, Partial, Fail, and Skip have optional key bindings under **Key Bindings → AddOns → CheckThat**. No key is set by default. They work while the card shows a step with Settings, Results, copy windows, and confirmations closed.
- **Can I read past results without opening that run?** On Home, choose a run under Past runs and select **View results**. Review the verdicts, filter, and export there. The active card keeps its step.
- **Why does a page or newer control look different?** CheckThat bundles its shared library (LibThatThat). Profiles requires the shared Profiles control. If the shared settings window is unavailable, CheckThat prints `"Shared settings are unavailable."` in chat—reinstall the full `CheckThat` folder and reload. Check the **Libraries** table on **Settings → About** (or copy `/ct log`, which includes library versions) when reporting a display problem.

### Profiles

- **Why can I not delete a profile?** Only unused named profiles can be deleted. Default, personal character profiles, and profiles assigned to any character are protected.
- **Will changing profiles affect my run?** Profile changes affect settings. Plans, runs, results, retention, and debug recording remain available across profiles.

### Combat, Run button & CT macro

- **Why is the Run button missing in combat?** The **Run** button is not available in combat. It returns when combat ends.
- **Why does a step have no Run button out of combat?** A step with more than four commands gets no **Run** button, so no command runs unseen. `/script` and `/dump` are never allowed.
- **How does the CT macro work?** With **Keep the CT macro on the current step** on (in **Settings → Advanced**), bind a key to the `CT` macro to play a plan with one macro key and the result keys. The macro holds `/ct macrorun <step id>` and commands, never a result, and updates out of combat only. Editing the macro pauses updates for the rest of that run; deleting the marker line keeps the macro for good. Steps over four lines or 255 characters get `/ct status`. The debug report shows `macroFollow`.

## Reporting a problem

1. Turn on debug logging with `/ct debug on` (or in **Settings → Advanced**).
2. Reproduce the issue.
3. Run `/ct log`, then press Ctrl+A and Ctrl+C to copy the read-only debug report. Remove any private information before you share it.
4. Open an issue on [GitHub Issues](https://github.com/NullStatBonus/wow-checkthat/issues) with your WoW client (Classic Era or WoW Forever), CheckThat version (`/ct version`), steps to reproduce, and the debug report.
