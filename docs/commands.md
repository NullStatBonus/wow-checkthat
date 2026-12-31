# CheckThat — Commands

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **Commands** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

`/checkthat` is the long form of `/ct` and takes the same arguments.

Save or cancel an open note before changing steps or runs, importing, reloading or recording a verdict with a slash command. This guard applies to CheckThat commands such as `/ct reload`. The game's `/reload` command can still discard an unsaved draft.

## Everyday commands

| Command | What it does |
| --- | --- |
| `/ct` | Open or close the checklist card. |
| `/ct settings [page]` | Open settings (Home by default) or jump to `home`, `plans`, `appearance`, `advanced`, `profiles`, `about`. During a run, you can also choose **Menu → Settings** when the menu is available. Profiles requires the shared Profiles control. |
| `/ct help [topic]` | List the commands, or show help for `appearance`, `diagnostics` or `runs`. |
| `/ct status [topic]` | Show the run status, the settings, or both. Topics: `run`, `settings`. |
| `/ct get <key>`, `/ct set <key> <value>` | Read or change a card setting. `/ct get` without a key lists them all (see [Settings keys](#settings-keys-ct-get--ct-set) below). |
| `/ct import` | Paste a plan string, or choose the built-in self-test or a recent plan. Format 2 plans require CheckThat 1.6.0 or later. |
| `/ct start [addon]` | Start a run for an imported plan (defaults to the current run's addon when omitted). The addon name works in any letter case. |
| `/ct focus <addon> <client> <version> <categories> <checksum>` | Paste the command from `guide.txt` after importing its plan. It starts just the listed categories. `<addon>` matches the imported plan's addon name case-sensitively, `<client>` is `era` or `forever`, and each category ID appears at most once separated by spaces. A different plan, client or loaded version, a pending or unverified card, or an unavailable category blocks the start. Completed cards need no `/ct end`. |
| `/ct end` | Close the current run after confirmation. Completed results count without this command. The card also has **End run** in its Menu. |
| `/ct pass [note]`, `/ct partial [note]`, `/ct fail [note]`, `/ct skip [note]` | Record the result of the current step, with an optional note. Partial means it mostly works. Point at a result button on the card to read what it means. |
| `/ct undo` | Undo the last result. |
| `/ct back`, `/ct next` | Move to the previous or next step. The card also has `<` and `>` buttons. |
| `/ct export` | Open the results string. Choose **Select all** and press Ctrl+C. |
| `/ct macro` | Create a macro for the current step. With **Keep the CT macro on the current step** on, the macro follows each step. |
| `/ct categories` | List each category of the run with its state and its passed, failed, and open counts. |
| `/ct tracker` | Open or close Categories. Use **+** to list steps, select the category title to jump to its first open step, or select **More** (•••) for actions. |
| `/ct run <category or step id>` | Show the first open step of a category (adding it if not picked), or show one step. |
| `/ct rerun <category or failed>` | Reopen the steps of a category, or every failed or unverified step with `failed`. Earlier attempts stay in the export. |
| `/ct version` | Show the CheckThat version. During a run it also reports the `version` fact so a plan can check for a minimum version. |
| `/ct reload` | Reload the interface so saved variables are written. |

## Debug & bug-report commands

| Command | What it does |
| --- | --- |
| `/ct debug on`, `/ct debug off` | Record or stop the debug log. |
| `/ct log`, `/ct log clear` | Open the read-only debug report for copying. Clear the debug log after confirmation. Runs and evidence stay in place. |
| `/ct checkerrors` | Send one test error through the current error handler and say whether CheckThat received it. The game may show the test error. It is not recorded. |

See [Reporting a problem](faq.md#reporting-a-problem) for step-by-step bug-report instructions.

## Settings keys (`/ct get` & `/ct set`)

| Key | Valid values | Default |
| --- | --- | --- |
| `card.scale` | Whole numbers `25`–`250` | `100` |
| `card.background-opacity` | Whole numbers `0`–`100` | `100` |
| `card.text-opacity` | Whole numbers `0`–`100` | `100` |
| `card.locked` | `on` or `off` | `off` |
| `card.sound` | `on` or `off` | `on` |

Example:

```text
/ct set card.background-opacity 80
```

## Tester & developer commands

The self-test and the tools use these commands. They work, but they are not stable: a later version may change or move them.

| Command | What it does |
| --- | --- |
| `/ct macrorun <step id>` | First line of the CT macro (see `/ct macro`). Compares the id with the step on the card and logs `macro run` or `macro stale`. Records no result. |
| `/ct selftest facts`, `/ct selftest error` | Report typed test facts, or raise a test error, for the self-test plan. |
| `/ct fact` | Report a test fact during a run. Used by the self-test. |
| `/ct sound <name>` | Play one result sound: `tick`, `chime-up`, `chime-down`, `attention`, or `finish`. Plays even with **Play result sounds** off. |
| `/ct census` | Record what this game client provides (globals and their values, the game's text, API tables, enums, named frames, widget methods and scripts, templates) in saved variables for `ct census`. Refuses in combat and waits while you fight. Warns at start and completion if other addons can affect the results or the loaded list is unavailable. |

## Command-line (`ct`) tools

For offline Lua testing, plan validation, and evidence harvesting commands (`ct test`, `ct offline`, `ct validate`, `ct collect`, `ct report`, and more), see [Which command proves what](tools-guide.md).
