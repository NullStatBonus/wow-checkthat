# CheckThat — Settings & Setup

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **Settings & Setup** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

## Opening settings

During an active run, choose **Menu → Settings** on the test card. Home opens. Close settings to return to the same step. Your results stay in place. If a client has no usable menu API, clicking **Menu** asks to end the run. Use `/ct settings` instead.

You can also type `/ct settings` to open Home, jump to a page with `/ct settings <page>`, or go to **Esc → Options → AddOns → CheckThat**.

## Settings pages

| Page | What it holds |
| --- | --- |
| **Home** | Current run (categories with their state, open the checklist, export results), Start a run (import a plan, pick a plan, pick categories, Start run), and Past runs. |
| **Plans** | Remove a plan. |
| **Appearance** | Size and opacity, position, Lock position, Reset position, and **Play result sounds** (on by default). |
| **Advanced** | **Runs to keep**, **Keep the CT macro on the current step** (off by default; see [Macro that follows the step](features.md#macro-that-follows-the-step)), **Run addon self-checks after login** (off by default; see [Entry points](features.md#entry-points)), and Debug (record debug information, show the debug report). |
| **About** | The command list and help. |
| **Profiles** | The profile in use, and **Manage profiles**: choose, create, copy, reset, or delete a profile. Characters can share a profile or each use their own. Plans, runs, and the debug log stay the same across profiles. |

## Profiles

- Chat names the profile at each login (`Profile in use: <name>.`) and at each switch (`Profile changed. Profile in use: <name>.`).
- The debug switch keeps its value across a profile switch, copy, or reset.
- `/ct status` names the profile in use, and the debug report (`/ct log`) prints `profile = <name>`.

## Run retention (`Runs to keep`)

- **Runs to keep** accepts values from **5 to 100** (default **20**) across all profiles.
- The oldest runs are deleted first, while any character's current run always stays.
- Extra runs are deleted when you start a new run, whether exported or not, and chat prints: `Deleted the oldest run (<plan>) to keep 20.`
- The debug report prints every setting and `Stored: <n> runs (limit <n>), <n> plan copies`.

## Key bindings

Pass, Partial, Fail, and Skip have optional key bindings under **Key Bindings → AddOns → CheckThat**. No keys are bound by default. Bindings work only while the checklist card is showing a step.

You can also bind a key to the `CT` macro when **Keep the CT macro on the current step** is enabled in **Advanced** (see [FAQ & Troubleshooting](faq.md#combat-run-button--ct-macro)).

## Changing card settings via slash commands

You can read or change card settings directly from chat with `/ct get <key>` and `/ct set <key> <value>`. See [Settings keys](commands.md#settings-keys-ct-get--ct-set) in [Commands](commands.md) for all keys, valid values, and defaults.

## Developer CLI setup

Running a test plan in WoW needs only the CheckThat addon. If you are an addon author setting up the offline CLI toolkit (`ct test`, `ct offline`, `ct collect`, coding-agent skills), see [Set up the tools](setup.md).
