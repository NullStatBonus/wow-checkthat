# CheckThat — Feature reference

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

How each CheckThat feature behaves. The README has the short version. Debug log lines are the proof a reviewer reads in `/ct log`. The report adds a display timestamp, addon and level to new entries while keeping the messages and numeric clocks that plans match.

## Run button

Click **Run** to execute the allowed commands for the current step. The button appears beside the first command when that command fits in the visible area. If you scroll it out of view, the button hides. During combat it stays hidden. When combat ends, CheckThat checks the current step and its position again.

- Select the command text to open a read-only copy. Choose **Select all** and press Ctrl+C. Copying a command leaves the step unchanged.
- A step with more than four commands has no **Run** button.
- `/script` and `/dump` are not allowed.
- There is no separate Reload button. A step that asks for a reload shows Run beside its `/reload` command. A step without that command, and a plan that asks to share the log after a reload, tell you to type `/reload`.

## Macro that follows the step

With **Keep the CT macro on the current step** on (Advanced, off by default), CheckThat rewrites the `CT` macro each time the card shows a different step. A player drags `CT` to a bar, binds a key to it and plays a plan with a macro key and the result keys.

- The macro starts with a marker line, `/ct macrorun <step id>`, then the step's commands. It never holds `/ct pass` or another result command, so every result is still the player's own key. The marker names the step the macro was written for. `/ct macro` writes the same body. The Run button never runs the marker.
- When the macro key runs, the marker compares its step with the step on the card. A match logs `macro run <step id>` and prints nothing. Another step prints "This macro is for step X. The card shows step Y." and logs `macro stale X card Y`. That happens after combat moved the step, with the setting off, or after you edited the macro and left the marker. The macro cannot stop its other lines, so the commands still run. The marker line only makes the press visible. If you delete the marker, nothing is logged. Evidence needs debug recording on. A plan reads these lines to show that the tester pressed the macro and when it was out of date. Each stale press is also counted as `macroStale` on the step record the card showed, and `ct report` and `ct diff` show the count.
- A step with no usable commands gets `/ct status` after the marker. A step with commands that no macro can hold (more than four lines, or marker and commands over 255 characters, or not allowed) gets the marker and `/ct status`, and the card says "This step has no macro: its commands do not fit in one."
- CheckThat never changes a macro in combat. After combat the first card refresh writes the macro for the step then shown.
- CheckThat writes only a macro it made. If you edit `CT`, it leaves that macro alone for the rest of the run and makes no second one. A new run, or ticking the setting again, takes the macro back while its first line is still the marker, so a stale macro recovers. It also takes back a macro that holds only `/ct status`, the text CheckThat writes when no step is open. Bodies compare without trailing spaces or new lines, because the game can hand a body back with them. If the game does not take an edit, chat says so once: delete `CT` in the Macros window, and CheckThat makes a new one. Delete the marker line to keep the macro for good. `/ct macro` makes a new one.
- CheckThat makes a macro when you turn the setting on and it has none of its own, and prints its name. The name is `CT`, or `CT2` to `CT9` when you already own `CT`. It prints one chat line if no slot is free.
- A result command in a step (`/ct pass`, `/checkthat fail`) never goes in the macro. The macro holds `/ct status` instead.
- The setting is in the debug report as `macroFollow`.

Debug log: `macroFollow on` and `off`, `macro set <step id>` each time the macro text changes, `macro not set <step id>: <reason>` once for each new reason a rewrite failed (`changed by the player`, `edit not taken`, `no free name`, `create failed`), `macro run <step id>` and `macro stale <macro step id> card <card step id>` when the macro key runs.

## Card menu

Use the small **<** and **>** buttons to browse steps. Click **−** to collapse the card or **+** to expand it. Your results stay in place. The **×** button hides the card and keeps the run active.

Use **Pass**, **Partial**, **Fail** or **Skip** to record the current result. Select **Undo** to reopen the previous result.

On the active run card, click **Menu** next to the CheckThat title. Click it again or press Escape to close the shared menu. **Menu**, **Categories** and **+ Add note** highlight when you point at them.

Select **+ Add note** to write up to 200 bytes. Select the green checkmark or press Enter to save it for this attempt. Select the red × beside the field or press Escape to discard your edits. Neither action records a verdict. Scrolling preserves your draft. Save or cancel an open note before changing steps or runs, importing, reloading or recording a verdict with a slash command.

- **Import...** opens the same box as the Import a plan button, with the built-in self-test and your recent plans. Enlarge the import window to see more of a long plan. The paste box keeps your draft. Your run stays in place until you import or pick a plan.
- **Settings** opens [Home](settings.md#opening-settings). Close settings to return to the same step with your results intact.
- **End run...** see [End run](#end-run).
- **Clear plan...** see [Clear plan](#clear-plan).
- **Results** opens the read-only result list when the shared window is available.

If the menu is unavailable, use `/ct settings` or `/ct export`. A failed menu leaves the run active.

## Clear plan

Choose Clear plan... in the card menu. CheckThat names the plan and asks first. If you agree:

- The run ends as with End run.
- The plan leaves your loaded plans and your recent list.
- The recorded results stay. The card shows "Run ended" with Export results, and the results string still works. The stored copy of the plan stays for the ended run.
- The ended card offers Import a plan in place of Start screen.

The start screen shows the plan title as its heading, with the count of steps this game client runs and "Ready to test. Select Start run." under it. A plan with no step for this client says "This plan is not for this game client. None of its steps run here." in amber, lists no categories and turns Start run off. With no plan the heading reads "No plan yet" and the line under it says "Select Import a plan to try the built-in self-test or paste a plan string." The start screen is always full width, also when a run is minimized, and its first button sits at the left edge. Under the step count a grey line lists the variables the plan reads: each log source's `global`, each `global-value` check's name and each `frame-text` check's name, sorted, up to six and then "and N more". It reads "Reads: MyAddonDB, OtherAddonDB. A results string can include what they hold." A `frame-shown` check is not listed: it saves only whether the frame is shown. A plan that reads none shows no line.

Open `/ct import`. Paste a `!CT1!` string and select **Import**, or open **Choose a plan** to load **CheckThat self-test (built-in)** or a recent plan. Selecting a plan imports it immediately. A successful import selects the same plan on Plans and the checklist. Starting from either screen or Choose categories asks before replacing an active run. The explicit `/ct start <addon>` command still starts directly.

An invalid string stays in the editor so you can correct it. The 120,000-byte limit includes surrounding spaces. **Cancel** closes the window without importing. If the copy window is unavailable, close the active dialog and try the copy command again.

The self-test comes from `plans/selftest.yaml`. Importing it again uses the stored copy and keeps one entry in the selector. The debug log records `imported plan CheckThat digest <digest>`.

Debug log: `plan cleared <addon>`.

**Unload plan** in Settings > Plans removes a loaded plan and keeps its runs, their results and the recent list. An open Start screen of that plan goes at once. Debug log: `plan removed <addon>`.

## End run

Once every selected card that applies has a Pass, Partial, Fail or Skip result, the run is complete. Type `/reload` or log out to save. You can still review or rerun cards.

To close the run, choose End run in the card menu or type `/ct end`. CheckThat asks first, also when no step has a result yet.

- An ended run keeps every result, note and attempt. Steps without a result stay as they were.
- The card shows "Run ended" with Export results and Start screen, and takes no verdict, Undo or Resume. Its text reads "Type /reload or log out to save this run. Select Export results to copy a results string to share."
- The export string, `/ct status run` and the debug report mark the run ended. The saved run holds an `endedAt` time. A run saved before this feature has none and reads as not ended.
- Start the plan again for a new run.

Debug log: `run ended <run id>`.

## Past runs

Home lists every stored run under Past runs, newest first. The **Run** dropdown selector shows `<MM-DD HH:MM> · <addon> · <plan title>` (truncated to 48 bytes). Below the selector, the summary shows the pass, fail, and open counts (plus partial, skipped, or unverified counts when non-zero), the character as `Name-Realm`, and `, ended` if the run has ended. The list stays hidden while no run is stored.

Pick a run, then choose:

- **Open run.**
  - An ended run shows its results on the card, read-only. If another unfinished run of yours is active, CheckThat asks first: `"Open this run to look at it? Your current run stays as it is."` Home labels it **Viewing saved run**. Results and export identify that plan and run. Use **Return to active run** to resume your unfinished checklist at the same step.
  - An unfinished run of your own becomes the current run. If another run of yours is active, CheckThat asks you to accept first. The question reads "Open this run? Your current run leaves the checklist and stays in Past runs." Past runs keeps it until Runs to keep deletes the oldest runs.
  - Opening the current run asks nothing.
  - The attempt that the opened run left open starts again, so lines that came from other runs do not count.
  - A run that has not ended and belongs to another character disables **Open run** with an inline note (`"You cannot open an unfinished run from another character."`); **View results**, **Export run**, and **Delete run** still work.
- **View results.** Opens the selected run for review without changing the current checklist. Filter by verdict, select a row to read its full title and last note, or export that run.
- **Export run.** Shows the results string. The line under it says "The results include your character and realm name.": every run records `character` as `Name-Realm`.
- **Delete run.** Names the run in full and asks first.

The Results window also opens from the card menu or the Home page's **View results**. Each row shows one check and its verdict in words and color. **Needs review** shows failed, partial and unverified steps. The filter and selection stay in place when you close a copy window or reopen Results for the same run. Choose **Focus actions** to navigate Export results and Close with the arrow keys. Enter or Space activates the focused command. Escape releases action focus before closing the window. An open Results, Settings, report, import window or confirmation blocks card verdict keys.

Debug log: `run open asked <id>`, `run opened <id>`, `run delete asked <id>`, `run deleted <id>`, `run pruned <id>` and `run exported <id>`. A cancelled question leaves no `run opened` line.

## Profiles

Settings live in a profile. Every character starts on the shared **Default** profile. The Profiles page (`/ct settings profiles`) uses the shared profile controls.

- **Switch profile** switches between the character's own profile and Default. **Existing Profiles** selects any listed profile for this character. Switching preserves both profiles' settings.
- **New** creates and selects a unique profile with default settings. A character profile from the old "Use separate settings for this character" checkbox is named for the character (`Name - Realm`) and remains in the list.
- **Reset Profile** restores the current profile to defaults. **Copy From** replaces its settings with the saved values of another profile. Both affect every character using the current profile.
- **Delete a Profile** removes only unused named profiles. Assigned, shared Default and personal character profiles are protected.
- Switch, Reset, Copy and Delete ask once for confirmation. Cancelling, leaving the page or changing the profile while a question is open discards that pending action. New accepts Okay or Enter without a second question. If the shared control is missing, CheckThat explains the problem in chat when you open Profiles.
- Plans, runs, the debug log and **Runs to keep** are account-wide. Profile operations preserve them, the selected run and its evidence.

Each login prints `Profile in use: <name>.` Switching or creating a profile prints `Profile changed. Profile in use: <name>.` and logs `profile changed to <name>`. Copy, reset and delete log `profile copied from <name>`, `profile reset` and `profile deleted <name>`. Cancelled actions produce no successful operation line. Debug recording keeps its value across a switch, a copy and a reset. Existing names containing vertical bars still show as typed. The card, the CT macro and the settings pages reflect the current profile's values. `/ct status` says "Profile in use: <name>.", and the debug report prints `profile = <name>` under Settings.

## Result sounds

When a step gets its result, CheckThat plays one short sound of its own (`CheckThat/Media/Sounds`), so a tester who watches the game hears what happened. The sounds play on the volume channel chosen under **Appearance → Sound** (Sound effects at the start), so its volume and mute apply. They play while the card is hidden or collapsed too.

| Sound | When |
| --- | --- |
| `tick`, a soft blip | You record Pass, Partial, Fail or Skip (a button, a key or `/ct pass`). |
| `chime-up`, two rising notes | CheckThat records a pass by itself. Steps that pass when the run starts play it once together. |
| `chime-down`, two falling notes | CheckThat records a fail by itself, such as a count that went over. |
| `attention`, two blips | A result is unverified: an automatic step reached its time limit, or you pressed Pass and the evidence is missing. |
| `finish`, three rising notes | The run's last open step gets its result. It plays in place of that result's sound, also when the passes at run start leave no open step. |

- **Play result sounds** in Appearance (`/ct set card.sound off`) turns them off. The debug report shows `card.sound`. A change of any card setting logs `setting <key> = <value>`, such as `setting card.sound = false`.
- Each sound played logs `sound <name> for <step id>`. With the setting off nothing plays and nothing is logged.
- Appearance includes a **Sound cue** selector with **Play** and a Silent choice. Sampling changes no setting, step or result. `/ct sound <name>` also plays one sound with the setting off. Played samples log `sound <name> for preview`.
- `tools/make_sounds.py` makes the sounds from a few notes each. They last 0.09 to 0.44 seconds.

## Runs to keep

Advanced sets how many runs CheckThat keeps (5 to 100, default 20), for all profiles.

- The oldest runs go first. The current run of any character always stays.
- CheckThat deletes the extra runs when you start a run, not while you move the slider. It deletes them whether or not they were exported, and chat names each one: "Deleted the oldest run (<plan title>) to keep 20." The debug log has `run pruned <id>`.
- A plan copy that no run, loaded plan or recent plan uses is deleted when you import or clear a plan, delete a run, or a run is pruned.

The debug report prints `Stored: <n> runs (limit <n>), <n> plan copies`, and the log reads `report requested: Stored: ...`.

## Commands of the addon under test

A plan for any addon lists the addon's command prefixes in `commands` ([Write a plan](authoring-plans.md#commands-of-the-addon-under-test)). The start screen says "Run buttons: ..." and, for a prefix the addon under test has not registered in the game, "No Run button, as the addon has not registered them: ...". Each sits on its own line, under the line of what the plan reads. The check runs again at each start and logs `plan commands offered: <list>; not offered: <list>`, then one line for each prefix with how the game answered: `plan command /ctp: SLASH_CTPROBE1 by CTProbe`, `plan command /help: SLASH_HELP1 secure`, or why there is no owner (`no SLASH_ global holds it (<n> keys)`, `no issecurevariable`). The game keeps most of `SlashCmdList` in the table behind it (its metatable's `__index`), so CheckThat reads both. An addon that calls `CheckThat.Commands` logs `commands declared by <addon>: <n>`. The debug report shows `Plan commands: offered <list>; not offered <list>` for the run's plan.

## Saved data revision

The saved data carries its shape revision, `CheckThatDB.global.dbRev` (1 today). Saved data from 0.21.0 or older has none and gets `dbRev = 1` at the next load, with no other change; the log reads `saved data rev 0 -> 1`. Data written by a newer CheckThat keeps its higher revision: an older version reads it as it can and never lowers the number, and the log says `saved data rev <n> is newer; left as it is`. The debug report prints `Saved data: rev <n>`, and adds `(newer than this version's <n>, left as it is)` in that case. A later change of shape adds a migration step from one revision to the next and never deletes data it cannot rebuild.

## Saved log positions

When a step opens, CheckThat saves where each log that the step checks stands: its length and its last 12 lines. It saves no other log.

- A step that checks a log without a saved position stays unverified. It never counts the whole log as new.
- A full log drops its oldest line with every new line. This is normal and CheckThat still finds where the step opened.
- Only when the last lines it saved are all the same line (a flood) can it not show that a line is absent. A "must not appear" check then stays unverified unless the line is there (then it fails).
- A plan can say how many lines a log keeps (`cap` on the log source). A log that holds fewer lines has never dropped one, so where the step opened is certain, also when the last lines are alike. CheckThat's own lists have caps: debug log 300, errors 100, facts 300. Declare your addon's log `cap` in `logs:` so absence checks and exact counts can pass while the log holds fewer lines (`ct from-md` adds caps for built-in log sources).
- When the last lines it saved appear more than once in the log (a repeated run leaves the same lines), CheckThat takes the last one as where the step opened and marks the position as not exact. A line that must appear can still pass. A "must not appear" check or an exact count stays unverified.
- A log of `{ t, msg }` entries (format `entries`, each entry with a number `t`) keeps the times of those saved lines too. A line then matches only at the same time, so a repeated block no longer hides where the step opened, also when the log is full. The position is exact unless the saved lines all have one time or the log's clock ran back. A long plan can then prove an absence or an upper count late in a run.
- A log that keeps a known number of lines (`cap`) and is full cannot show that nothing new arrived when it again reads the saved last lines: the new lines may have pushed the old ones out. An absence check stays unverified then.
- Runs saved by an earlier version keep working.
- **Excerpt.** When an attempt records fail or unverified, CheckThat keeps the first 20 new lines (each cut to 200 characters) of every log the step checks, as `excerpt` on the attempt. A log that cannot be read, or whose start is lost, adds none. A pass keeps none. A run keeps at most about 60 000 bytes of them and of the check hit text below: the oldest attempts lose theirs first, so an export stays under its 2 MB limit. The results string stays version 1: the field is added, and older readers ignore it. `ct report` prints the lines under the attempt. Debug lines can hold private data, so check an excerpt before you share a results string.

## Step cleanup

A step's `cleanup` shows in amber after the step has a result: `"Then: <cleanup>"` under a held result, and `"First, after the last step: <cleanup>"` at the top of the next step until that step has a result. It is saved in `ui.cleanup`, so a reload keeps it.

Debug log: `cleanup of <step id> shown next`.

## Version of the addon under test

When a run starts, CheckThat reads the `Version` line of the TOC file of the plan's addon (not its own) and saves it as `targetVersion` on the run. It lets a tool name the addon version a result belongs to: `ct diff` shows it in its header and `ct trend --by target` names each column by it. The key is missing when the addon is not installed, has no version or the client cannot say. It is never the text "unknown", and a tool reads a missing key as unknown. A run that is reopened or continued keeps the version it started with. `writerVersion` is the version of CheckThat and is a different key (see [Results format](results-format.md)).

The game build belongs to each attempt. If a patch occurs between opening a step and recording its result, the attempt keeps its opening `build` and adds `finishedBuild`. Ending the run after a patch preserves completed results. A background check still waiting for evidence can cross an update.

Each attempt also keeps the CheckThat version that opened it, in `writerVersion`. If another version records the result, for example after an update, the attempt adds `finishedWriter`. A later save by a newer CheckThat changes the run's `writerVersion` only, so it gives no credit to older attempts. An attempt from before formatRev 10 has no `writerVersion`, and CheckThat never infers one.

## Which lines decided a check

A check that did not pass says what it looked at, so a reviewer or another tool can name the log lines that decided it. CheckThat saves this on the outcome of the attempt (the same read the check judged, so the lines cannot differ from the result). The results string stays version 1 and every key is optional (see [Results format](results-format.md) for the version numbers and the rules for a tool that reads a run): a run saved by an earlier version has none of them, and a tool reads that as unknown, never as zero.

| Key | Meaning |
| --- | --- |
| `kind` | `log`, `log-sequence`, `fact` or `state`. |
| `scope` | `attempt` (the lines after the step opened) or `session` (the whole retained log). Logs and facts only. |
| `since` | `run` for a check that read the lines after the run started (a plan's `scope: run`); then `scope` is absent. |
| `source` | The log source the check read. |
| `label` | The label the plan gave the check, if any. |
| `rule` | What the check required, in words, at most 120 characters: `absent: contains "FAILED"`, `count at most 1: pattern "ERR"`, `sequence of 3 lines`, `fact [KT] level eq 3, all`. It holds the plan's literals, which can be a log line. |
| `shape` | The same rule with the plan's literals left out: `absent: contains "…"`, `fact [KT] level eq …`. Safe to show where log text is not. |
| `window` | How many lines the check looked at. |
| `matched` | How many matched: lines, facts that pass the operator, or sequence items found in a row. Missing when the window was lost. |
| `unchecked` | How many lines or facts a pattern could not be run on because they took too long (see Patterns). They are neither matches nor misses. Missing when there were none. |
| `hits` | At most 3 of `{ n, line }`: `n` counts from 1 inside the window, `line` is the text cut to 200 characters. A sequence hit also has `item`, a fact hit also has `value`. |
| `stoppedAt` | A sequence: the first item that was not found. |
| `observed` | A state check: the value it read, cut to 80 characters. |
| `trimmed` | `true` when the hit text was dropped to keep the run small, so a missing `hits` is not "nothing matched". |

- **Which hits.** A forbidden line: the first lines that match. A count over its bound: the first line past the bound, then those after it. A sequence: the last item reached. A fact with `last`: the last fact. With `all`: the first facts that broke the operator, even when later ones passed. With `any`: the last facts that were rejected. With `missing`: the facts that arrived. A line that was never there (unverified, no match) has `matched: 0` and no `hits`.
- **Which outcomes.** Every outcome that is not a pass, also in an attempt that passed (a failing diagnostic never gates it). Passing outcomes keep none of these keys, and the check does not build them.
- **Position and excerpt.** For `scope: attempt` the position `n` is the same position as line `n` of the excerpt of that source, when `n` is 20 or less. Hits carry their own text, so a hit past line 20 is still shown.
- **Size.** Hit text and `observed` count toward the byte budget of a run with the excerpt, for every attempt that kept them (also a passing one). The oldest attempts lose them first, keep `rule`, `shape`, `matched`, `window` and `why`, and set `trimmed` on each check that lost text.
- **In the tools.** `ct report` and `ct browse` say "since the run started" after the source of a run-scoped check and mark no excerpt line for it, because its positions count from the run start. They show `unchecked` as "N not checked (they took too long)", and `ct report --format json|junit` keeps it.
- **Privacy.** A results string names the character and realm (`character`), and the export window says so. Hit lines and values come from debug logs and can hold private data, as the excerpt can. A plan may read any global of any addon, and the `observed` value, the hits and the excerpts hold what it read. The start screen lists those variables before you start, and the debug report shows `Plan reads: <names>` for the run on the card (`none` when it reads none). Check a results string before you share it. `ct report --format json|junit` gives the `shape` as the rule, and leaves line text, values and the full rule out unless you add `--lines`.
- **Cut text.** The JSON encoders (the addon's and `tools/ct.py`'s) read only well-formed UTF-8. A stray, truncated, overlong or surrogate byte sequence gives U+FFFD for each byte and keeps the ASCII after it, so the export always decodes. Text from the game is valid UTF-8, so this only affects text cut in the middle of a character.
- **Contract.** `schema/run-results.schema.json` describes the run record. `ct` rejects a revision whose hits are malformed and names it in `status`.

## Time between two lines

A `log-sequence` check matches lines in order. An item after the first can also give `within`: the whole seconds its line may come after the line of the item before it. The check then reads each line's time, which the `entries` format keeps; CheckThat's own debug log is one.

Good to know:

- A line that came too late, a line that did not come, and a source that keeps no time for its lines all leave the check unverified, never failed. The card gives the reason "line N of the sequence did not appear", where N is the item whose line it could not place. The log and the report say "sequence stopped at item N".
- `within` is 1 to 600 whole seconds, and only an item after the first may give it.
- A plan that uses it needs plan revision 3. An older CheckThat refuses the plan and says so.

## Step card

- **Title.** The step title is the strongest text: the game's large font, two points larger, with an outline. Without `CreateFont` the stock large font stays.
- **Setup.** Setup, the plan's preamble at the start and the section intro sit in one line that folds. It opens by itself the first time a step shows in a run. Blocked requirements stay outside it.
- **Do.** One sentence, or one checkbox for each listed action. A click on the box or its text ticks it. Ticks are yours: they never record a result, and Pass needs none. A finished step shows its ticks read-only. Debug log: `step <id> action <n> ticked` or `cleared`.
- **Hints.** Under Do: Reloaded after a reload, Print Screen, the reload request and the macro that does not fit. A reload marks the open run of your character, also while the card shows a past run from Past runs. Chat then reports that run, and the debug log says `resumed run <id> after load`.
- **Expect.** One sentence, or one clickable checkbox for each listed result (1–6 items; records `expectTicks` per attempt without recording a verdict). Debug log: `step <id> expect <n> ticked` or `cleared`.
- **Checks.** A step with required checks lists them under a small green "Automatic checks" heading ("Automatic checks (CheckThat records the result)" on an automatic step). A step with none is yours and shows no heading. A check judged only at the result (an absence, an upper-bound count) shows "(checked when the step gets its result)".
- **Result buttons.** Point at Pass, Partial, Fail or Skip to read what the result means: "The step worked as expected.", "The step mostly worked, with a small problem.", "The step did not work as expected." and "You cannot test this step now."
- **Unverified line.** An unverified step shows an amber line with the reason in plain words, such as "no matching log line" or "line 2 of the sequence did not appear". A hint to turn on a debug log names the addon under test: "no new log lines from MyAddon; check that its debug log is on". A reason the card has no words for says "check /ct log for details". The debug log keeps the English reason: `step <id> unverified evidence unverified: <reason>`.
- **Note.** "+ Add note" until you click it. A note you typed stays with the attempt.
- **Pause after each result.** When you or CheckThat record a result and the run moves on, while the card is shown and expanded, the card keeps that step on screen and fades to the next step over 3 seconds. It shows only the step title, the result in one large word in its color (Passed, Partial, Failed, Skipped), "Recorded by you" or "Recorded by CheckThat", and the note. The next step opens, and an auto step's timer starts, when it shows. A click on < or > ends the pause. A result key or button during the pause records nothing and says so in chat ("The card now shows the next step. That press recorded no result."), so a double press never judges the next step. An unverified result, a collapsed card and a hidden card do not pause. A plan can shorten the pause after a result that CheckThat recorded with `resultPause` (0 to 3 seconds). Below half a second CheckThat also looks at automatic steps ten times a second and plays no sound for each automatic pass. Your own results keep the 3 seconds. Debug log: `card holds <id> for 3 s`, and `result <verdict> ignored: the card was showing a result`.

## Steps for one character

A requirement with `class` or `profession` and `unmet: inapplicable` makes a step inapplicable on a character that does not match. CheckThat checks it when the step opens, records no attempt, and moves on. The step leaves progress, like a step for the other client. Going back to it shows "Does not apply:" and the requirement's text, with no Redo: a rerun of its category checks it again. It keeps its place when you add or remove a category. Unknown data counts as met. Debug log: `step <id> inapplicable: <text>`. The run saves the text as `unmet` on the step.

## Automatic steps

A plan step can set `auto: true`. It must verify by assertions only (no `player`) and have at least one required check. A check that something did not happen (an absence, a missing fact, a count of exactly or at most n) needs a `timeout`.

- While the card is shown, CheckThat re-reads the checks twice a second and records the pass itself when every required check is met.
- A step can also set `timeout` (5 to 300 seconds, counted from when the step opens, also across `/reload`). When the time runs out, a contradicted check records fail and missing evidence records unverified. A check that is wrong for a moment and then right passes.
- A check that something did not happen cannot be shown the moment it holds, as more could arrive. The step waits for its timeout and records pass if the check still holds. It records fail at once when the check can no longer hold, such as a third report when it needs exactly two. The card shows the seconds left.
- CheckThat only reads the logs and state the card already shows. It never sends input or runs a command.
- Pass, Fail, Skip and Undo still work and win if you press them first.
- The card says "Recorded: Pass (by CheckThat)" on a step recorded this way.
- A hidden game interface, or a Start screen for another plan, stops recording until the run shows again. A hidden card does not stop it.
- After an automatic unverified result the step waits for you and does not retry by itself.
- A step with `background: true` watches while you play, including when you close a manual card. The check starts when you include its category. It records the result without moving the current card. Checks continue during a result pause, on the Start screen and while you review an ended run. The tracker follows the run you are viewing. Return to your active run to see its updated counts. Hiding the entire game UI pauses polling.
- A step with `async: true` is judged once when the run starts (or a rerun reopens it), against the whole retained log. A pass is recorded then, the attempt carries `at: "start"`, and the card goes past it. Going back to it shows "checked by CheckThat when the run started". A step that does not pass at start settles on its turn. The window is the whole retained log, also lines from earlier sessions, so use a check only this build can meet (a `version` fact with `eq`, a state probe). Undo or Redo reads the whole log again. A category you add during a run has its async steps judged when it joins. Debug log: `step <id> pass auto at start evidence matched`.
- The `wait-event` action kind is valid only on an auto step. The card shows "Wait. CheckThat records the result when the checks below are met." unless the step has its own text.

Debug log: `step <id> <verdict> auto evidence <result>`. The report adds `auto=<count>` to the counts and marks the step.

## Facts from other addons

An addon under test can tell CheckThat what it did. CheckThat records the fact as one log line, and a plan checks it like any other log line.

```lua
if CheckThat and CheckThat.Report then CheckThat.Report("MyAddon", "bagFull", true) end
```

- `CheckThat.Report(addon, key, value)` records `[addon] key=value` and returns true. It records nothing and returns false when no run is open or an argument is not valid. It never raises an error.
- `addon` is 1 to 32 letters, digits, `_` or `-`. `key` is 1 to 48 of the same plus `.`. `value` is a string of up to 120 characters with no control characters, a finite number or a boolean. Tables and functions are refused.
- One addon can record 30 facts a second. Facts over that are dropped. The list keeps the newest 300 lines.
- `/ct version` prints the CheckThat version. With a run open it also reports the fact `[CheckThat] version=<major*10000 + minor*100 + patch>`, so 1.1.0 is `version=10100`. A plan starts with a step that runs it and checks `op: ge` against its own version, because a game that loads an older copy of the addon gives results that mean nothing. With no run open it only prints.
- `/ct fact` reports the fact `[CheckThat] selftest=1` through the same call. The self-test step "Report a fact" runs it with the Run button, so a plan can test the API with one click. With no run open it says so and records nothing.
- `CheckThat.Entry(addon, name, fn)` registers a function a plan step can call (see [Entry points](#entry-points)). It returns true when it stores the entry.
- `CheckThat.Snapshot(addon, key, tbl)` (API 5) stores a bounded in-memory copy of `tbl` (max 64 snapshots, 64 keys per table, depth 4, 100-char string cap) for `kind: snapshot` assertions. See [Make your addon testable](debug-logging.md#publish-an-optional-snapshot-api-5).
- `CheckThat.API_VERSION` is 5. Later versions only add to the API. A call that works now keeps working.
- CheckThat keeps the lines in `CheckThatDB.global.facts`. A plan reads them as a log: `global: CheckThatDB`, `path: global.facts`, `format: strings`. See [Write a plan](authoring-plans.md#facts-from-the-addon-under-test).
- A step counts only the facts reported after it opened. A fact is data and CheckThat never runs it.

Debug log: `facts recorded <addon> <key>` and `facts dropped ...` with the reason. The report adds `Facts: <count>, last: <line>`.

### Entry points

An addon can expose a function for a test to call:

```lua
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    if CheckThat and CheckThat.Entry then CheckThat.Entry("MyAddon", "add", function(a, b) return a + b end) end
end)
```

- Add `## OptionalDeps: CheckThat` to your TOC so CheckThat loads first, or register at `PLAYER_LOGIN` (an addon whose folder name sorts before `CheckThat` loads before `CheckThat` without `OptionalDeps`). CheckThat refuses a bad name (up to 32 letters, digits, `_` or `-` for the addon and up to 42 for the entry) or a value that is not a function. A registration while a run is open is fine: a run survives `/reload`.
- A step names the entry in `call: {addon: MyAddon, entry: add, args: [2, 3]}`. Arguments are text, numbers or booleans. CheckThat calls it when the step opens, outside combat, and never calls anything the addon did not register. On an auto step the fact settles the step. On a step you judge (not `auto`), the card shows the fact's check as met before you decide, and your Pass is judged with it and the step's other checks: a wrong answer turns Pass into Fail. A plan with a call on a step that is not auto needs plan revision 4.
- The outcome is the fact `[MyAddon] entry.add=5`. Several returns join with commas. Other outcomes: `(none)`, `threw: <text>`, `not registered`, `refused: in combat`. The step checks it as any fact line.
- A step that stays open across a reload does not call again.
- A call that opens in combat is refused (`refused: in combat`), and the attempt waits (`callWait` in the run record). When combat ends, CheckThat calls the entry again in the same attempt: at the card's next refresh, at the next automatic check, or before your result is judged. The newer fact then decides the step.
- A step can also run an ordered batch of 1–20 registered entry calls with `suite:` (and optional `teardown` entries), pausing automatically if combat starts (`step <id> suite paused for combat` / `suite resumed after combat`, API 5 / plan revision 5).
- **Run addon self-checks after login** (**Settings → Advanced → Self-check**, off by default) calls the entries that the auto steps of your imported plans name, about 3 seconds after login and never while in combat or while a run is open. It records no fact and opens no run. It prints one chat line, such as `Self-check: 2 of 3 entry checks matched. First miss: <step>: <line>`. A step matches when all its required checks (`state`, `snapshot`, `fact`, and non-absent/non-count `log` checks on `global.facts` including `equals`, `contains`, and `pattern`) pass. A step whose check reads a value an earlier step captures (`{name}`) is skipped, as no run holds the value. It runs code that other addons registered, so leave it off unless you test them. The setting is in the debug report as `loginCheck`.

Debug log: `self-check: <matched> of <total> entry checks matched`, `self-check skipped: in combat`, `self-check skipped: a run is open`, `loginCheck on` and `off`, `entries registered <addon>.<name>`, `entries called <addon>.<name>: <result>` and `entries refused ...`. A call refused in combat logs `step <id> call waits for the end of combat`, and its second call `step <id> call again after combat`.

### Values from an earlier step

A `log` check with a `pattern` can keep the value it matched for a later step: `capture: npc`. When the check passes in a recorded result, CheckThat keeps the first capture of the pattern on the last matching line (the whole match when the pattern has no capture), cut to 80 characters. A check of a later step reads it as `{npc}` in `equals`, `contains`, `pattern` or `value`.

- In a `pattern` the value's magic characters are escaped, so `5.1` matches only `5.1`. A pattern (or a `matches` value) that reads a value must stay within 200 bytes with each value at its longest, 160 characters escaped (a letter such as é takes two bytes); validation refuses it otherwise, so use `contains` or `equals` for a long line.
- A filled `value` compares as the type of what the check reads: with a fact or a global that holds a number, `5102` is the number 5102; with `true` or `false`, a boolean; with text (`frame-text`, `bind-location`, a text global, `contains`, `matches`), it stays text, so `007` stays `007`.
- Only a name the plan captures is replaced. Any other `{text}` stays as it is.
- The value belongs to the run. It is saved on the attempt (`captures`), so it survives `/reload`. Only a capturing step whose result is pass or partial gives its value, from the attempt that holds that result. Undo, a rerun, or a Redo that does not pass takes the value back; a step that failed or is unverified gives none.
- A check that reads a value no step of this run took is unverified with "no value for {npc}: no step of this run captured it". The card shows it as not met.
- Validation refuses a name that is not a letter followed by letters, digits or `_` (at most 32), a `capture` on a check that is not a `log` pattern or that has `absent` or `count`, a name captured twice, and a check that reads a name in or before the step that captures it. A plan that uses `capture` needs plan revision 4.

Debug log: `step <id> captured <name>=<value>` after the result that kept it. The value is also in the run record as `captures` on the attempt.

### Run start and end

An addon can learn when a run of its plan starts and stops, so it can set up and restore its own test state:

```lua
CheckThat.OnRun("MyAddon", function(event, info)
    if event == "start" then --[[ put your test settings in place ]] else --[[ restore them ]] end
end)
```

- `CheckThat.OnRun(addon, fn)` returns true when it stores `fn`. A second call for the same addon replaces the first. A bad name or a value that is not a function returns false. Call it when the player logs in.
- `event` is `"start"` or `"end"`. `info` is a new table each time with `plan` (the plan title), `digest`, `runId` and, for `end`, `reason`. The reason is `ended` (End run or Clear plan), `replaced` (another run took the card) or `deleted`.
- Only runs of a plan that names the addon call it, and only the open run of the current character. `end` comes before the `start` of the run that replaces it.
- `start` also comes when the tester opens an unfinished run again, and once when the addon registers while its run is already open. After a reload it can come again for the same run, so make it safe to run twice. A reload never sends `end`.
- CheckThat calls the function after it saves the run, in `pcall`. A Lua error in it goes to the debug log, and to the Lua error list while a run is open. The run is not changed.
- `CheckThat.ActiveRun(addon)` returns the plan title of the open run of that addon, or nil. Use it at login to restore state that a run left behind when the addon was not loaded.

Debug log: `runevents registered run callback <addon>`, `runevents called <addon> start`, `runevents called <addon> end <reason>`, `runevents failed <addon> <event>`, `runevents callback error <addon>: <text>` and `runevents refused a run callback ...`.

## Key bindings

Pass, Partial, Fail and Skip are in Key Bindings under AddOns, CheckThat. They record the same result as the card buttons, with the note typed on the card, and no key is set by default. A key does nothing, and says so in chat, when the card is hidden or shows no step with buttons. Keys never send a protected action. They are also blocked while Results, Settings, an import or copy window, or a confirmation is open. With debug on, a key writes `[ct] key <result>` before it records, or `[ct] key <result> ignored: card not visible` when it does nothing.

## Categories and the tracker

A plan groups its steps into categories. A plan that declares none uses each section as a category, so every plan has them.

A background check waits for its prerequisites even with the card closed. If a required addon loads later, the next poll starts the attempt. The tracker updates when the check settles. The debug log records `step <id> pass auto evidence matched` for a successful check. Undo reopens a background check without moving the foreground card. A check blocked for the whole run ends unverified without an attempt. A character who cannot meet an `unmet: inapplicable` requirement sees that result instead.

- **Choose.** **Settings → Plans** and the card start screen list the plan's categories with a checkbox each, all checked. Clear the ones you do not want. A plan with one category shows no list. The card start screen lists up to 8 categories. A plan with more shows "N of M categories picked" and a Choose categories button. The button opens a window with the same checkboxes, 14 entries a page, and Previous and Next buttons. **All** and **None** change the same chosen categories. **Start run** is available there and needs a selected category with steps for the client. It is blocked in combat. Scroll if labels wrap or the window is short. **Settings → Plans** lists 24 at a time with Previous page and Next page. Both lists change the same choice.
- **Not picked.** A step in a category you did not pick is deselected. It is not offered, it does not count as open and it cannot fail the run. The report lists it apart from skipped steps.
- **Focused runs.** Import the plan from a verification handoff and paste its `/ct focus` command. CheckThat checks the client, plan checksum, loaded addon version and available categories. Once all selected cards have a result, the next focus command can start without `/ct end`. Reload leaves the completed card hidden. A rejected command leaves the active run and category preferences untouched. A successful start logs `[ct] run started`. The run retains the imported plan checksum.
- **Categories window.** Open **Categories** on the card or type `/ct tracker`. Choose **All checks**, **Open** or **Needs review**. Click the filter again to close it. The window remembers its position and reopens after a reload if you left it open.
- **Read the steps.** Use **+** or **−** on the left to expand or collapse a category. The current step stays selected. A page shows up to 14 rows, including expanded steps. Wrapped text grows the window up to 500 UI units or the available screen height. Scroll inside the page first, then past its edge, or use **Previous** and **Next**.
- **Jump.** Select the title to go to the first open step in a picked category. Select an available step to show it directly. A jump records no result. Unavailable steps say **not picked**, **not for this client** or **does not apply**.
- **More (•••).** Use the right button for category actions. **Add to run** includes a category and keeps your place. **Go to first open step** moves you to it. Escape closes the menu first. The command `/ct run <category>` includes the category and goes to its first open step.
- **Remove from run.** Remove from run (a row menu item) takes a picked category out of the run. It shows only for a category with no result. It refuses when a step of the category has a finished attempt, so no result is lost, and when it is the last picked category; a line says why. The shown step stays unless it was in the removed category, then the card moves to the next open step. Add to run brings it back. Log: `select <id>` and `deselect <id>`.
- **Rerun.** Rerun category (a row menu item, and `/ct rerun <category>`) asks first, then reopens the steps that have a result. Earlier attempts stay in the export. Undo no longer reaches those steps. A step that Undo or a rerun reopened carries `reopened` in its saved record until it gets a new result or leaves the run. The report shows it as "awaiting retry", also when Undo removed the step's only attempt.
- **Rerun failed.** `/ct rerun failed`, and the row menu item Rerun failed and unverified steps in all categories, asks first and then reopens every picked step whose result is fail or unverified, in every category. Passed steps stay. `failed` is reserved: a plan cannot use it as a category id, or as a section id when it declares no categories. The question and the message use the singular for one step.
- **Progress.** The card shows the run status and the number of checks completed, even when collapsed. Up to eight categories have separate segments. Unpicked categories stay dark. Larger plans share one bar. Choose **Menu → Results** to see totals for passed, partial, failed, skipped, unverified and pending steps. Background checks can update the Categories window while the card is closed.
- **Retry.** If the category list cannot display, select **Retry** to display the current list. Your selected categories, results and run stay intact.
- **Colors.** Red: a step failed. Yellow: a step is partial or unverified. Green: every step has a result and one passed. Blue: some steps are still untested, whether or not others have results (the words say "untested" or "in progress"). Grey: every step skipped. A category you did not pick is shown dim. The same words and counts show on the Home page and in `/ct categories`.
- **Appearance.** The tracker follows the card's scale and opacity settings. Zero background removes its panel fill and edge. Shared action and selection cues retain their styling.

Debug log: `show step <id>`, `trigger <category|step> <name>: step <id>`, `undo <step id>: reopened`, `verdict refused <step id>: step has a result`, `select <category>`, `rerun <category or failed>: <n> steps reopened`, `tracker open`, `tracker expand <category>`, `tracker collapse <category>`, `screenshot-marker <step id> <attempt> [<verdict>]`. The report adds `Categories: overall <state>` and one line for each category.

## Unit-test checks

A step can check more than a log line. Every check is data. Nothing in a plan runs.

- **Fact values.** `kind: fact` reads the facts an addon reports with `CheckThat.Report`. A value is a boolean for `true` and `false`, a number when it reads as one, else text. Operators: `eq`, `ne`, `gt`, `ge`, `lt`, `le`, `between` (two numbers, ends included), `approx` (with `tolerance`), `in` (a list), `matches` (a pattern, held to the same rules as a log `pattern`: see [Write a plan](authoring-plans.md#unit-test-checks)), `contains`, `type` (number, boolean or string), `exists` and `missing`. If no matching fact arrived, the check is unverified. Facts that break the operator fail. `which` is `last` (default), `any` or `all`.
- **Counts.** `count: { exactly: 2 }`, `min` or `max` on a `log` or `fact` check. Too many fails. Too few is unverified, as the line can still arrive. A count that allows none follows the rules of an absence check. A check that is judged at the verdict (an upper-bound count, an absence, a missing fact) shows as failed on the card as soon as it can no longer pass, such as a third report when the step needs exactly two. A count of exactly n, an absence and a check that a fact is missing need a log whose last twelve lines are mostly different, or a log of `{ t, msg }` entries whose times change, so the start of the step can be found. A plan that checks them should report something that changes on each call. The self-test adds a `seq` fact for this. On an automatic step, `exactly` or `max` requires a `timeout`: the step fails immediately if the count goes over, or passes at the timeout if the count still holds.
- **Quiet sources.** A log source with `quiet: true` treats no new lines as a result, so an absence check or a count of zero can pass.
- **State operators.** `state` checks accept the same new operators.
- **State probes.** A `state` check reads one value and changes nothing. The probes: `addon-loaded` (an addon folder), `global-value` (a global, or a dotted `path` into it), `frame-shown` (a named frame), `money` (copper), `bag-free-slots` (bags 0 to 4 summed, or the one `bag`, 0 to 4), `item-count` (one item in your bags, by `id`), `frame-text` (a named frame's text, cut to 80 characters), `bind-location` (the place your Hearthstone is bound to, as text, cut to 80 characters), `in-combat` (true or false), and nine plan revision 5 UI/CVar/tooltip/taint probes: `frame-rect`, `frame-overlap`, `frame-alpha`, `frame-strata`, `frame-texture`, `frame-enabled`, `cvar-value`, `tooltip-line`, and `is-secure`. `bind-location` and `in-combat` need plan revision 4; `kind: snapshot` assertions and the nine UI probes need plan revision 5; `ct: 2` visual declarations need CheckThat 1.6.0+ (plan revision 6). A value the game does not answer or hides (a secret value) leaves the check unverified, never 0 or false; a free-slot sum with one unreadable bag is unverified. `frame-text` reads text only. None of the reads is protected, so they answer in combat. Bank bags are not read: their numbers differ between the clients. A failed `money` check does not save the amount. A `frame-text` name is listed on the start screen as a `global-value` name is, because what it says can reach the results string.
- **Patterns.** A log `pattern`, a sequence item's `pattern` and a `matches` value are Lua patterns of up to 200 characters. Import and `ct validate` refuse one that Lua cannot read (an open `(` or `[`, a lone `%`, a back reference to a capture that is not there) or that holds a NUL byte (write `%z`; Lua 5.1 ends a pattern at a NUL). A plan stored before this can still hold one: its check is never run and is unverified with the reason "pattern opens a capture it does not close ... it was not run" (an absence or a count of at most n does not pass either). A line is matched whole, in one of three ways. A pattern with no special character is a plain search. A pattern with at most one `*`, `+` or `-` (a leading `.*` or `.-` does not count, and is dropped: only the first position is tried), at most three `?` and no back reference runs `string.find` on a line of up to 2000 characters when its estimated work is at most 4000000 (at most about 4.5 ms measured). Everything else runs in CheckThat's own matcher (`Model/Pattern.lua`, a port of the Lua 5.1 one), which finds what `string.find` finds and counts its steps (one for each item matched, character tested or set item read). When a line takes more than 40000 steps (2 to 7 ms measured: a pattern with several wildcards or big sets on a long line of repeated text), the line is left unchecked: it is neither a match nor a miss. A check that needed it (an absence, a count with a maximum, a positive match with no other matching line, a sequence, a `matches` fact or state) is unverified with "a log line took too long to check with this pattern", never pass and never fail. A match on another line still passes; for a fact with `which: any`, a value that matched wins, and with `which: all`, a value that broke the operator decides. One card refresh may spend 150000 steps on lines it has not seen (about 11 to 18 ms; a native call is charged what it is worth in steps). A result that CheckThat records (a verdict, an automatic pass, a timeout) has no allowance: it judges every line, so a saved result never says "still checking". When that is spent, the rest of the lines are "pending": the check is unverified with "still checking the log (the card tries again)" and the next refresh goes on. The answer for each pattern and line is kept (two generations of 20000 pairs; the older one is dropped when the newer one is full at the start of an evaluation), so a refresh over lines already seen costs nothing. `equals` and `contains` are plain searches.
- **Plan checks at import.** The plan check also refuses a field of the wrong type (a log source, requirement, preamble, handoff, intro, setup, label or matcher that is not what it must be), so a hand-made string is rejected at import and never stored.
- **Blocked actions.** While a run is open CheckThat records each `ADDON_ACTION_BLOCKED`, `ADDON_ACTION_FORBIDDEN`, `MACRO_ACTION_BLOCKED` and `MACRO_ACTION_FORBIDDEN` event as one line in `CheckThatDB.global.blocked`: the time, a counter, the addon the game named in brackets (`macro` for a macro event), the event and the function (50 kept, 10 a second). It listens for the events itself, so the list is the same with or without BugGrabber, and BugGrabber's copies of these events are not Lua errors: they stay out of `global.errors`, so a "no Lua error" step gives the same result on every install. A plan reads the list as a quiet `strings` source (`absent: true` for "nothing was blocked", `contains: "[MyAddon]"` for one addon). Taint can make the game name another addon than the one whose code ran; the line says what the game said. A client without one of the events skips it. The log reads `<event> <function> by <addon>`, and the debug report `Blocked actions: <n> recorded`.
- **Execution limits.** When a run starts or resumes, CheckThat observes the client error frame when available. The debug log says `[errors] observing client error frame`. The game retains the global handler. The report uses `current` for active capture. A replaced handler that interrupts observation changes it to `blocked`. Clients without the display hook use the fallback handler. When the run ends, it restores the previous handler if it still owns the slot. Recursive calls into the same handler stop. The first CheckThat execution limit warning per UI load logs `[errors] CheckThat exceeded the script execution limit`. An idle warning does not use up the first warning in a run.
- **Missing error evidence.** When CheckThat loses sight of the handler, it records one warning per step or interruption. Repeated refreshes preserve earlier errors. Even a filter for one addon cannot prove an absence across a known gap. An unchanged handler may still suppress messages before they reach the observed frame.
- **Lua errors.** While a run is open CheckThat records each Lua error as one line in `CheckThatDB.global.errors` (the time, a counter, the addon in brackets, then the message cut to 200 characters; 100 kept, 30 a second). The addon is the name in `Interface\AddOns\<Name>\` in the message, or `?` when there is no path. A library an addon carries has that addon's path; a library loaded as its own addon has its own name. A plan checks one addon with `contains: "[MyAddon]"` or `pattern`. The time and counter make every line different, so a check that no error appeared can find where the step began. The fallback chains to the handler that was set before, so other addons still see the error. BugGrabber makes `seterrorhandler` do nothing once it has the slot. Then CheckThat reads BugGrabber's list and records one line for each rise of an error counter, so a repeated error counts too. When nothing records errors (no handler of ours and no BugGrabber), judging a result adds a line that says so, and a no-error check fails. A plan reads the list as a quiet `strings` source: an absence check is "no Lua error", a `contains` check is "this error happened". The first error of each step also keeps its call stack in `CheckThatDB.global.errorStacks` (one line, same time and counter as its error line, cut to 600 characters, 20 kept, never the locals). With BugGrabber holding the slot, the stack is the one BugGrabber stored. `/ct log` shows the newest as `Last error stack:`. When another addon takes the fallback error handler after CheckThat, CheckThat sets its own again (at most once a second, from the card refresh and before a result is judged). A step that reads the error list shows the amber line "CheckThat cannot detect new Lua errors." on the card while nothing records errors, and lays the card out again when it comes or goes. Limits: an error that another handler swallowed before CheckThat took the slot back is not recorded, and while CheckThat cannot see errors the line it adds is tagged `[CheckThat]`, so a check for one other addon's name can still pass (the amber line says so).
- **Error coverage.** CheckThat says how sure it is that it receives Lua errors. `confirmed`: its own handler is in the slot, or BugGrabber's list is readable, or the client's error frame passed it a message from the current handler in this session. `unconfirmed`: it watches the error frame and no message has arrived yet. An older handler that keeps errors to itself stays `unconfirmed`. `blocked`: nothing records errors. A new handler or frame starts again. A finished attempt stores `errorCoverage` when the weaker of the coverage at its opening and at its result is not `confirmed`. Coverage does not change a verdict.
- **Error check.** `/ct checkerrors` sends one marked test error through the current handler and says whether CheckThat received it. The marker is never recorded as an error and no check can see it. The game may show it. CheckThat sends it only when you type the command. Outside a run, the handler hook is removed again afterwards.
- **Self-test commands.** `/ct selftest facts` reports `level`, `ratio`, `mode` (`"fast"`), `flag` (`true`), two `hit` facts, and a changing `seq` counter. `/ct selftest error` passes a test message to the error handler. The game may show its error window.

Debug log: `errors recorded an error`, `errors dropped errors: over 30 a second` and `errors another addon took the error handler: set ours again` (the first five times a run). The report adds `Errors: <count> recorded, handler: current|replaced|blocked|off, coverage: confirmed|unconfirmed|blocked`. `/ct checkerrors` adds `errors error check: received, coverage confirmed` (or `not received`).

## Client census

For simulator calibration, enable only CheckThat and CTProbe, reload, then run `/ct census`. CheckThat checks the loaded addons at the start and again at completion. The early probe is also allowed. A warning leaves the diagnostic capture available. If other addons are loaded, repeat the capture after disabling them and reloading. If the list is unavailable, the capture cannot establish which addons were loaded. The final debug line records `[census] addons extra` or `[census] addons unknown` without listing addon names.

`/ct census` records what the running client provides, so the author tools know which names the game has (`ct census` turns it into a manifest: [Maintain CheckThat](maintaining.md#client-census)). It changes no setting and calls no game action. It creates a few hidden sample frames, which disappear at reload. It records:

- every global name the game itself defines, with its Lua type, read with `rawget`, so no game metatable runs. A global last written by addon code (the game's `issecurevariable` says it is not secure) goes to a separate `insecure` list with its type and no members, so another addon's saved variables never add members, and a game name that an addon replaced is not lost. The log line counts these as addon names;
- the members (name and type) of each API namespace and public table, one level deep, read with `next`, so no game metatable runs. A table counts when its name starts with a capital letter (`C_AddOns`, `Enum`, `MenuUtil`) and it is not a frame (a frame has a userdata in slot 0). A member another addon added is left out. A table with more than 2000 members is cut there and its name goes to `truncated`. A member key that is not a plain identifier is left out of this list, so a character name used as a key never lands in it (a whole-number key is recorded apart). A table with no such member is not listed;
- the method names of sample widgets (not sorted in the game; `ct census` sorts them) (Frame, Button, EditBox, Cooldown, FontString, Texture and others), read from the metatable of one hidden frame with no name for each type. A type the game refuses to create goes to `unavailable`. The sample frames stay until you reload, because the game cannot free a frame;
- the folder names of the loaded addons (`addons`).

It also records what the fake client of the author tools needs to answer as the game does:

- the game's values and text: number and boolean globals, and string globals whose names start with a capital letter (in the game's language);
- the values of each enum, and the numbers, booleans and short strings of each table, one level further down too (`RAID_CLASS_COLORS.WARRIOR`), with tables the game keeps behind a metatable (`SlashCmdList`) read through it;
- each named frame's type, whether it is protected, and its child keys; the scripts each widget type has; and the XML template names. Nothing is created to read them;
- the object type of a named frame when its metatable names a different type than `GetObjectType()` answers (rev 4, #393). Measured 2026-12-06 on 1.15.9.71313 and 1.60.1.71309: no named frame differs, so `objTypes` is empty; `ChatFrame1` is a `Frame` on both clients. The fake client uses this at offline level 9 only;
- the values that are the same for every player and that addons read at load (rev 3, for offline level 8): what a closed list of functions answers with no arguments (only values that depend on the client build: the kind of build; nothing from your machine, region, realm, account or character), each console variable's default (never the value you set; read one at a time within the walk's budget), each font object's font (not one an addon set), the item quality colours, and the `rtable` helpers table.

**Privacy.** Any value or name that holds your character, realm, guild or BattleTag name as a whole word is left out, and a member another addon replaced is kept apart from the game's. The census takes several minutes on Forever and pauses in combat. What each saved key holds is in [Maintain CheckThat](maintaining.md#client-census).

When the client has no `issecurevariable`, or it does not accept a table, the census cannot tell the game's names from an addon's. It then keeps every name, marks itself `unfiltered`, and ends its log line with "unfiltered". A table whose member check gives no answer for a real key is marked the same way (the member is kept). `ct census` then drops the global names that start with a loaded addon's folder name.

The walk takes small steps. Each step is one read of the game: a global name, a type, or one member of a table. A frame takes about 8 ms of reads when the client has a clock, otherwise 250 reads, so a large table is read over several frames (2000 members at most for each table). A client with no timers (or one that refuses them) does the whole walk in one pass and stops at combat; it is never left busy. If the game's names cannot be read (the global table changed during the walk), the walk stops, the saved census stays as it was, and the chat says "The client census could not read the game's names. The saved census is unchanged." It does not start in combat ("Run /ct census after combat ends."). When combat starts during the walk it waits, and carries on when combat ends. A second `/ct census` while one runs says "A client census is already running." The start says "Client census started. Wait for the completion message before you reload or log out." The end says "Client census complete. Type /reload or log out to save it."

The result goes to `CheckThatDB.global.census`, one census for each client (the newest, with its `build`, for example `1.15.9.70576`), only when the walk is complete. A run that stops early (reload, logout) stores nothing and leaves the older census as it was. A new complete census replaces it, whatever its build. A census saved in the older one-for-each-build shape is dropped when the addon loads.

Debug log: `[census] enums <n> with <v> values`, `[census] values <n> strings <s> fields <f> nested <d> frames <r> templates <t> skipped <k>` and `[census] returns <n> cvars <c> fonts <f>` come just before the done line. `[census] started <build>`, `[census] paused for combat` (once for each pause), `[census] resumed`, `[census] failed names unreadable` (the walk stopped and kept the older census) and `[census] done <build> <n> globals <m> tables <k> widget types <a> addon` (`<a>` counts the globals other addons defined; " unfiltered" follows when the client could not tell).

## Long titles

A title that does not fit stays inside the card and ends with "...". The minimized card shows it on one line and shows the whole title when you point at it. The expanded card allows two lines. A single word that is wider than the card is cut too.
