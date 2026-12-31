# CheckThat — Settings & Setup

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **Settings & Setup** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

## Opening settings

During an active run, choose **Menu → Settings** on the test card. Home opens. Close settings to return to the same step. Your results stay in place. If the menu is unavailable, type `/ct settings`.

You can also type `/ct settings` to open Home, jump to a page with `/ct settings <page>`, or choose **Open settings** under **Esc → Options → AddOns → CheckThat**. The shared window uses a sidebar at normal widths and a page selector when narrow. Drag its title area to move it or use the lower corner to resize it. If a page cannot load, choose **Retry** or select another page. Retry displays the page again and keeps your saved choices. If the whole window is unavailable, check that the full CheckThat folder is installed and reload the interface.

## Settings pages

| Page | What it holds |
| --- | --- |
| **Home** | Select a past run to see its counts. Continue the current checklist, review results or export them. |
| **Plans** | Import or select a plan, choose categories, start a run or unload the plan. |
| **Appearance** | On **Theme**, choose the colors and the look of the CheckThat windows. On **Card**, set the size, opacity and position of the checklist. On **Sound**, set **Play result sounds** (on by default) and hear samples. |
| **Advanced** | On **Runs & macro**, set **Runs to keep** or enable [Keep the CT macro on the current step](features.md#macro-that-follows-the-step). On **Self-check**, enable [Run addon self-checks after login](features.md#entry-points). Both switches default to off. On **Debug**, record debug information or show the report. |
| **Profiles** | The profile in use, with controls to switch, reset, create, copy or delete profiles. Characters can share a profile or use their own. |
| **About** | Read the getting started guide and compare embedded and active libraries. Choose **CLI** for commands. |

## Home

Select a saved run to see its counts, character and ended status. Open it to change the checklist. Selecting a row alone preserves the active run.

When you open a finished run from Past runs, **Viewing saved run** names the plan and run used by **View results** and **Export results**. Select **Return to active run** to continue the unfinished checklist at the same step.

## Plans

The checklist and Plans share your selected plan. Importing a plan or choosing a recent one selects it on both screens and returns the category list to its first page. Canceling or failing an import keeps your previous selection.

Starting from Plans, the checklist or Choose categories asks before replacing an active run. Cancel to keep working. The explicit `/ct start <addon>` command still starts directly.

**Unload plan** keeps the recent list and all saved results. The built-in self-test stays available through **Import a plan**.

## Appearance

Under **Theme**, choose a theme for every CheckThat window. New profiles and reset profiles start with **LTT Classic**. Profiles from CheckThat 1.8.1 or earlier keep the **Black** theme and the opacity they had. You can toggle **Use its own theme** to separate CheckThat from the theme shared across compatible LibThatThat addons, pick a **Background color**, adjust size, background opacity, **Text opacity** (minimum 20%), and **Icon opacity**, or click **Default look**. The size and opacity in this tab apply to the settings, results, import and report windows.

Under **Card**, set the look of the checklist, Categories and Choose categories. Use the sliders or exact number fields for size (25–250%), background opacity, and text opacity. Press Enter to accept a typed value or Escape to discard the draft. At 0% background opacity these windows lose their fill and borders. Action and selection cues retain their shared styling. Turn on the position lock to prevent moving these windows. **Show sample** opens the checklist, **Reset position** moves it back, and **Default look** restores size and opacity.

Under **Sound**, choose a sound cue and select **Play** to hear a sample, including when **Play result sounds** is off. Choosing a cue changes the sample only. **Volume channel** sets which of the game's volume sliders applies to result sounds and samples. It starts at Sound effects.

## Profiles

Open Profiles from Settings or type `/ct settings profiles`. Settings start on the shared **Default** profile. Look below the window title for **Profile: Default** or the name you selected. The name updates on every page when you switch.

| Section | Control | What it does |
| --- | --- | --- |
| Current Profile | **Switch profile** | Switch between your character's own profile and the shared Default profile. |
| | **Reset Profile** | Restore the active profile to its default settings. This affects every character using it. |
| Choose a profile | **New** | Enter a unique name and select **Okay** or press Enter. This creates and selects a profile with default settings. |
| | **Existing Profiles** | Select a profile to use on this character. Both profiles keep their own settings. |
| Manage profiles | **Copy From** | Replace the current profile's settings with a copy from another saved profile. |
| | **Delete a Profile** | Delete an unused named profile. Shared Default, character profiles and assigned profiles are protected. |

Switch, Reset, Copy and Delete each ask once for confirmation. Select Cancel, press Escape or leave the page to cancel. New accepts names of 1 to 50 characters and rejects duplicate names, vertical bars and control characters. Copy and Delete are disabled when no eligible profiles exist.

If the shared control is missing, opening Profiles shows a message in chat. Other supported settings still work. Plans, runs, **Runs to keep** and the debug log are shared across all profiles.

- Chat names the profile at each login (`Profile in use: <name>.`) and at each switch (`Profile changed. Profile in use: <name>.`).
- The debug switch keeps its value across a profile switch, copy, or reset.
- `/ct status` names the profile in use, and the debug report (`/ct log`) prints `profile = <name>`.

## Run retention (`Runs to keep`)

- **Runs to keep** accepts values from **5 to 100** (default **20**) across all profiles via either its slider or its exact number field.
- The oldest runs are deleted first, while any character's current run always stays.
- Extra runs are deleted when you start a new run, whether exported or not, and chat prints: `Deleted the oldest run (<plan>) to keep 20.`
- The debug report (`/ct log`) prints every saved setting (including `theme`, `card.soundChannel`, window look, and saved positions), library versions, and `Stored: <n> runs (limit <n>), <n> plan copies`. Note that `card.soundChannel` is configured in Settings and is not exposed through `/ct get` / `/ct set`.

## Key bindings

Pass, Partial, Fail, and Skip have optional key bindings under **Key Bindings → AddOns → CheckThat**. No keys are bound by default. Bindings work only while the checklist card is showing a step and no Settings, Results, import or copy window, or confirmation is open. In Results, choose **Focus actions** to navigate its footer commands with the arrow keys. Enter or Space activates the focused command. Escape releases that focus before closing the window.

You can also bind a key to the `CT` macro when **Keep the CT macro on the current step** is enabled in **Advanced** (see [FAQ & Troubleshooting](faq.md#combat-run-button--ct-macro)).

## Changing card settings via slash commands

You can read or change card settings directly from chat with `/ct get <key>` and `/ct set <key> <value>`. See [Settings keys](commands.md#settings-keys-ct-get--ct-set) in [Commands](commands.md) for all keys, valid values, and defaults.

## Developer CLI setup

Running a test plan in WoW needs only the CheckThat addon. If you are an addon author setting up the offline CLI toolkit (`ct test`, `ct offline`, `ct collect`, coding-agent skills), see [Set up the tools](setup.md).
