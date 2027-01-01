# CheckThat — In-game test plan

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

These are CheckThat's own manual release checks, not a template for other addons. To write a test plan for your addon, see [Write a plan](authoring-plans.md).

`make test` covers the plan format, evidence checks, run logic, settings and commands against a fake game. This plan keeps only what needs a live client: drawing, protected buttons, reload resume and saved variables.

Setup: copy `CheckThat/` into `Interface/AddOns/`, type `/console scriptErrors 1`, then `/reload`. The same plan ships as `plans/selftest.yaml`: import `build/plans/selftest.ct` with `/ct import` to run the self-test steps inside CheckThat itself. Each check is one action, a `Check:` line with what you should see, and a `Log:` line for the reviewer. Run each section on WoW Forever and on Classic Era.

## Release triage

Not every section below runs on every release. Use this table to pick the checks that match your change:

| Scope | Sections | When to run |
| --- | --- | --- |
| **Mandatory per-release checks** | 1–5, 10, 12–14, 31 | Every `CheckThat/` addon release (on both Classic Era and WoW Forever). |
| **Tools, skills & optional flows** | 6, 7, 28, 29, 30 | When skills, census, author CTProbe, browser preview, or shared windows change. |
| **Historical build-pinned CTProbe calibration** | 8, 9, 11, 15–27 | On demand only—when recalibrating the offline simulator for a new WoW client build or investigating a live-vs-fake mismatch. |

## 1. Load

1. **No Lua errors.** Log in with the addon enabled.
   Check: no error window appears and the addon is in the AddOns list.
   Log: none; on screen only.

## 2. Settings window

1. **Open the window.** Type `/ct settings`.
   Check: a window titled CheckThat opens with Home, Plans, Appearance, Advanced, Profiles and About in that order. The active profile appears below CheckThat. Narrow the window to use the page selector.
   Log: none; on screen only.
2. **Game Settings entries.** Open Esc, Options, AddOns, CheckThat.
   Check: CheckThat and its five pages are listed and open.
   Log: none; on screen only.
3. **Size.** On Appearance, choose **Card** and set Size to 150, then `/ct set card.scale 100`.
   Check: the card resizes with each change and the slider shows 100 afterwards.
   Log: none; on screen only.
4. **Zero opacity.** Set Background opacity to 0.
   Check: no background or border is drawn. The text stays readable.
   Log: none; on screen only.
5. **New profile.** Needs `/ct debug on`, the Default profile, and no saved profile named `Test`. In Profiles (`/ct settings profiles`), enter `Test` in New and press Enter.
   Check: the header reads **Profile: Test**. Chat says "Profile changed. Profile in use: Test." The card has the default size and opacity.
   Log: one `profile changed to Test`.
6. **Cancel switch.** With Test active and the Default switch question open, press Escape.
   Check: the question closes. Test remains active.
   Log: no `profile changed to Default`.
7. **Back to Default.** With the Default switch question open again, select Switch profile.
   Check: chat names Default. The card looks as it did before check 5.
   Log: one `profile changed to Default`; saved variable `profileKeys` names Default for this character.
8. **Delete unused profile.** With Default active, open Delete a Profile.
   Check: Test is listed. Default, personal profiles and profiles in use by other characters are absent.
   Log: `profileKeys` and `profiles` are unchanged.
9. **Confirm deletion.** With the Test deletion question open, select Delete Profile.
   Check: Test disappears from Existing Profiles. Default remains active.
   Log: one `profile deleted Test`; Test is absent from `profiles` after reload.

## 3. Run

1. **Debug on.** Type `/ct debug on`.
   Check: chat says "Debug recording is on."
   Log: `[ct] debug on`.
2. **Import opens the window.** Type `/ct import` and choose "CheckThat self-test (built-in)" at the top of the "Choose a plan" list. Then type `/ct start CheckThat`.
   Check: the window opens at once with the plan title as its heading, "N steps. Ready to test. Select Start run." under it, and a Start run button. After you select Start run (or type `/ct start CheckThat`) the card shows "Turn debug recording on" (the card records its result by itself once you type the command) with one copyable command and a progress bar. A short card has no scrollbar. Pass, Partial, Fail and Skip have colored underlines. Undo has none.
   Log: `[ct] run started`.
3. **Choose a plan.** Type `/ct import` again, open the "Choose a plan" list, then press Escape.
   Check: the editable import window is titled "Import a plan" and has a plan selector. The list shows "CheckThat self-test (built-in)" first and only once. Escape closes the list. The import window stays open and the current step stays selected.
   Log: no new `imported plan` or `run started` entry.

   **Resize a draft.** With a long plan string in the paste box, drag the bottom-right corner down.
   Check: the box grows below the selector. Your text stays in place. Import and Cancel stay below the box.
   Log: no new `imported plan` or `run started` entry. Close the import window with Cancel before the next check.
4. **Run button.** Open the second step and click Run. The button sits inside the card beside the first command.
   Check: chat shows a status line, and the card moves on by itself without Pass.
   Log: `[ct] status requested`, then `[ct] step self.secure pass auto evidence matched`.
5. **Reload resume.** Open the third step and click Run.
   Check: after the reload the card is on the same step, the hint under Do says "Reloaded", and chat says the run continues. Within a minute the card moves on by itself.
   Log: `[ct] resumed run`, then `[ct] step self.reload pass auto evidence matched`.
6. **Card in combat.** Start a fight with a training dummy. Drag, collapse and expand the card.
   Check: the card moves and collapses and no "action blocked" message shows.
   Log: none; on screen only.
7. **Run in combat.** On a step with a Run button, start a fight with a training dummy and move to the next step with the card's > button.
   Check: the Run button is hidden during the fight. After the fight it shows again and runs the commands of the new step.
   Log: none; on screen only.
8. **End run.** Start a run and give the first step a result. Click Menu in the card header and choose End run, then select Cancel. Choose End run again and answer Yes.
   Check: after No the run goes on unchanged. After Yes the card shows "Run ended" with Export results and Start screen, and its text starts with "Type /reload or log out to save this run." It has no Undo or Resume. Starting the plan again opens a new run.
   Log: `[ct] run ended`, and `/ct status run` ends with "(run ended)".
9. **Long step title.** Start a run. Open the plan file and give the current step a title of more than 100 characters, or use a plan with one. Click the card's - button to minimize the card, then point at the title.
   Check: the title stays on one line inside the card and ends with "...". A tooltip shows the whole title. The header has no step counter. The count under the category bar is the only one. After you click + the title wraps to at most two lines.
   Log: none; on screen only.
10. **Long plan name.** Import a plan with a title of more than 100 characters, with no run active.
   Check: the text stays inside the card and the Start run button shows at the left edge.
   Log: `[ct] imported plan`.
11. **Import from the card menu.** Start a run. Click Menu in the card header and choose Import.... Press Escape.
   Check: the Menu control highlights when you point at it. The menu lists Import, Settings, End run and Clear plan in that order, followed by Results when available. The paste box opens, and after Escape the run is unchanged.
   Log: none; on screen only.
12. **Clear plan.** Start a run and give the first step a result. Click Menu and choose Clear plan.... Press Escape on the question. Choose Clear plan... again and answer Yes.
   Check: the question names the plan. After Escape the run goes on. After Yes the card shows "Run ended" with Export results and Import a plan, and the recent plans list in the import box no longer holds that plan. Export results still works.
   Log: `[ct] plan cleared`.
13. **Start screen over a minimized run.** Start a run and minimize the card with the - button. Import another plan.
   Check: the card widens to full size. The plan title and the text under it stay inside the card and Start run sits at the left edge. With no plan loaded, Import a plan sits at the left edge instead.
   Log: `[ct] imported plan`.
14. **Reopen a past run.** End one run and start another. Open Esc, Options, AddOns, CheckThat, Home. Under Past runs, pick the ended run and press Open run. Accept the question.
   Check: the ended run's row ends with "ended" and the current run's row does not. A question comes first and says your current run stays. After you accept, the card shows that run as "Run ended" with its results. Open the current run again: the card returns to it with no question.
   Log: `[ct] run open asked`, then `[ct] run opened`.
15. **Delete a past run.** Under Past runs, pick a run and press Delete run. Press Accept.
   Check: the question names the run and comes first. After Accept the run leaves the list. With no run left, Past runs disappears.
   Log: `[ct] run delete asked`, then `[ct] run deleted`.
16. **Runs to keep.** Keep at least six runs. In Advanced → Runs & macro, drag Runs to keep down to 5 and back up to 15. Then start a run.
   Check: the list keeps every run while you drag. Lower the slider to 5 and start a run: the list keeps five runs and the oldest are gone. The run on the card stays.
   Log: `[ct] run pruned`.
17. **Macro follows the step.** In Advanced → Runs & macro, turn on Keep the CT macro on the current step. Drag the CT macro from the macro window to a bar and bind a key to it. Bind keys to Pass and Skip under Key Bindings, AddOns, CheckThat. Start a run with a plan that has commands. Play three steps with only those keys. End the run, start it again and press the macro key once.
   Check: each press of the macro key runs the commands of the step on the card, and the Pass key moves the card on. The macro never records a result by itself. After the restart the macro key runs the commands of the first step, and chat shows no warning about the macro.
   Log: `[ct] macroFollow on`, then `[ct] macro set <step id>` for each step with a new macro text, and `[ct] macro run <step id>` for each key press on the step the macro was written for. No `[ct] macro not set` line.

18. **A result needs Redo.** Pass a step, press the back arrow to show it, then type `/ct fail`.
   Check: chat says the step has a result and to use Redo this step or Undo first. The step still shows Pass.
   Log: `[ct] verdict refused <step id>: step has a result`, and no `[ct] step <id> fail` line for it.
19. **Tick the actions of a step.** Import `build/plans/checkthat-0.21.ct`, start it and play to "Tick each action". Click the first box, then the text of the second action, then the second box again.
   Check: each click ticks or clears its box. The Setup line was open when the step first showed. Pass works with a box empty.
   Log: `[ct] step ct2100.checklist action 1 ticked`, then `action 2 ticked` and `action 2 cleared`.
20. **The card pauses on each result.** Press Pass on "Tick each action". On "The card pauses on an automatic result", click Run.
   Check: each time the card keeps the step title, shows "Passed" in large green letters with "Recorded by you" the first time and "Recorded by CheckThat" the second, fades for about 3 seconds, then shows the next step at full brightness.
   Log: `[ct] card holds ct2100.checklist for 3 s` and `[ct] card holds ct2100.pause for 3 s`. A plan with `resultPause: 0` logs no `card holds` line for a result that CheckThat recorded.
21. **A result key during the pause.** Bind a key to Pass. Press the back arrow, press Redo on "The card pauses on an automatic result", click Run, and press the key while the card fades.
   Check: chat says "The card now shows the next step. That press recorded no result." The next step has no result.
   Log: `[ct] result pass ignored: the card was showing a result`.
22. **The step title stands out.** Look at any step title on each client.
   Check: the title is larger than the other text and has a dark outline. Take a screenshot for the listing page.
   Log: none; on screen only.
23. **A reload while the card shows a past run.** Import any plan and type `/ct start <addon>`. Type `/ct end`. Type `/ct start <addon>` again. Open Esc, Options, AddOns, CheckThat, Home. Under Past runs, pick the run marked "ended" and press Open run. Type `/reload`.
   Check: chat says "Reloaded. Your run continues on the same step." and names the second run. Open the second run from Past runs. Its step says "Reloaded" under Do and does not ask for another reload.
   Log: `[ct] resumed run <id>` names the second run.

24. **A plan for an addon CheckThat does not know.** Install CTProbe from the CTProbe folder and log in. Type `/ct import`, paste `build/plans/any-addon-commands.ct`, and look at the start screen. Select Start run and play the three steps.
   Check: the start screen says "Run buttons: /ctp." and, on the next line, "No Run button, as the addon has not registered them: /help." The second step has a Run button, and clicking it prints a CTProbe "record status" line. The third step lets you copy /help and has no Run button.
   Log: `[ct] plan commands offered: /ctp; not offered: /help`, then `[ct] plan command /ctp: SLASH_CTPROBE1 by CTProbe` and `[ct] plan command /help: SLASH_HELP1 secure`, and `/ct log` shows `Plan commands: offered /ctp; not offered /help`.

25. **A step's cleanup.** In the self-test, play the "Record a Lua error" step: click Run.
   Check: under the result the card says "Then: Close the game's error window if it opened." The next step starts with "First, after the last step: Close the game's error window if it opened." in amber, and the line is gone after that step has a result.
   Log: `[ct] cleanup of self.error shown next`.

26. **Result sounds.** Turn the game's sound effects on. Type `/ct debug on`, import `build/plans/sounds.ct` with `/ct import` and select Start run. Play every step as the card says.
   Check: you hear two rising notes when the run starts and after each automatic pass, also while the card is closed; two falling notes when CheckThat fails a step; two short blips at one pitch when a step is unverified; one soft blip for each Pass or Skip you press; nothing while result sounds are off; and three rising notes on the last step. Each "You heard" step passes.
   Log: `[ct] sound <name> for <step id>` for each sound, for example `[ct] sound chime-down for snd.fail`, no sound line for `snd.off`, and `[ct] sound finish for snd.last` at the end.
27. **Result buttons explain themselves.** On any step, point at Partial.
   Check: a tooltip says "The step mostly worked, with a small problem." It goes away when you move the pointer off the button.
   Log: none; on screen only.
28. **Settings during a run.** With one result saved and another step open, choose **Menu → Settings**.
   Check: Home opens. When you close it, the same step and the previous result remain on the card.
   Log: none. Check on screen.

## 4. Evidence

1. **Auto-check ticks.** On a step with the green "Automatic checks" heading, do the action.
   Check: the listed check changes from the waiting icon to a green check within a second, and "All checks detected. Press Pass." shows.
   Log: none; on screen only.
2. **Back and forward.** Press < then Redo, then >.
   Check: the earlier step shows what was recorded with a Redo button; Redo brings back the verdict buttons; > returns to the current step.
   Log: none; on screen only.

3. **Unverified without evidence.** Type `/ct debug off`, repeat the first step of a run and press Pass.
   Check: the card stays on the step. Its amber line says "no new log lines from CheckThat; check that its debug log is on". If you finish every other step, the card returns to this step instead of showing the run as complete.
   Log: none; on screen only.
4. **Export.** Finish the run, type `/ct export`, then `/reload`.
   Check: a box shows a string starting with `!CT1!`, and the line under it says "The results include your character and realm name." After the reload `WTF/Account/<account>/SavedVariables/CheckThat.lua` holds the run.
   Log: `CheckThatDB.global.runs` holds the run with its steps, each with a category.
5. **Harvest.** On the computer with the game, run `tools/ct.py collect` and then `report` (see docs/setup.md).
   Check: `evidence/REPORT.md` lists the run and no unverified evidence.
   Log: none; read the report.
6. **Automatic step shows who records it.** Press < on the card after an automatic step finished.
   Check: the finished step says "Recorded: Pass (by CheckThat)".
   Log: `[ct] step self.secure pass auto evidence matched`.
7. **Hidden card still records.** Setup: on the Run button step, hide the card with `/ct` and type `/ct status`. Then type `/ct` to show the card.
   Check: the card opens on the next step.
   Log: `[ct] status requested`, then `[ct] step self.secure pass auto evidence matched` before the card is shown.
8. **Export window covers the Run button.** On the Export results step, click Run (or type `/ct export`).
   Check: the results window opens over the card and the Run button is hidden behind it. Clicking the window does not press Run. The window has a title bar and a scroll box, and its status line says to press Ctrl+A, then Ctrl+C. Typing in the box changes nothing.
   Log: none; on screen only.
9. **Run button leaves with its step.** Finish the run on the Export results step, then fight a training dummy until combat ends.
   Check: the results screen shows no Run button, before and after the fight.
   Log: none when the button stayed hidden; one `[ct] run button hidden: nothing to run on this screen` line for the screen if the game showed it and CheckThat hid it again.

10. **A fact is recorded during a run.** Setup, in this order: type `/ct debug on`. Type `/ct import`, paste the contents of `build/plans/selftest.ct`, press Import, then select Start run. Do the first three steps as the card says. On the "Report a fact" step, click Run on the card.
   Check: chat says "Reported the test fact." and the card records the step as passed by itself and moves to "Export results".
   Log: `[facts] recorded CheckThat selftest`, and `[ct] step self.facts pass auto evidence matched`. A `/ct log` report holds `Facts: 1, last: [CheckThat] selftest=1`.
11. **No fact once the run has ended.** Setup: after check 10, click Menu in the card header, choose End run and answer Yes. Then click the chat box, type `/ct fact` and press Enter.
   Check: chat says "No run is open, so the test fact was not recorded."
   Log: no second `recorded CheckThat selftest` line. A new `/ct log` report still holds `Facts: 1, last: [CheckThat] selftest=1`.

12. **A screenshot inside a step reaches the report.** Setup: a plan with a step that has `screenshot: true` (for example, running WoW on one machine with the game folder mounted on another). Open that step, press Print Screen once, then press Pass. Run `ct collect --wow <game folder> --verbose`.
    Check: `collect` says "1 new screenshots". It does not say a screenshot matched no attempt. If it does, it names the gap in seconds: that gap is the clock difference between the two computers.
    Log: `evidence/runs/<run id>/shots/` holds `<step id>__<file name>`, and `report` lists it under the step.
13. **The run names the version under test.** Setup: another addon (such as `HelloCT`) is installed and enabled, and its plan is imported. Start a run for that addon, then type `/reload`.
    Check: the run starts and the card opens as usual.
    Log: the run in `CheckThatDB.global.runs` holds the current `formatRev` and `targetVersion` equal to the `## Version:` line of the tested addon's TOC.
14. **A step for another class, and a step checked at run start.** On a character that is not a Mage, import `build/plans/checkthat-0.21.ct` and play it past "Checked when the run starts".
   Check: the card never shows "A step for a Mage" or "Checked when the run starts". With the back arrow, the Mage step says it does not apply, with the reason, and the other says CheckThat checked it when the run started. In the Categories window, the Mage step says "does not apply".
   Log: `[ct] step ct2100.mage inapplicable: This step is for a Mage.` The report shows `attempt 1: pass at run start` for ct2100.start and "not for this character" for ct2100.mage.
15. **The start screen names the variables a plan reads.** Type `/ct import`, paste the contents of `build/plans/selftest.ct` and press Import. Do not start the run.
   Check: under "N steps. Ready to test. Select Start run." a grey line says "Reads: CheckThatDB. A results string can include what they hold."
   Log: after you select Start run and type `/ct log`, the report shows `Plan reads: CheckThatDB`.

16. **A line within a few seconds of the one before it.** Setup: debug recording is on, and a plan step runs one secure macro that holds `/ct debug on` and then `/ct status`, with a `log-sequence` check on CheckThat's own log (format `entries`) whose second item gives `within: 5`.
    Check: the step's check is met when you click Run.
    Log: the attempt's check has `rule: sequence of 2 lines`; a check that did not pass has `stoppedAt: 2`.

17. **Your money and free bag space.** Setup: a character with at least 1 copper and one free slot in its bags, and a plan step with two `state` checks: `probe: money, op: ge, value: 1` and `probe: bag-free-slots, op: ge, value: 1`.
    Check: both of the step's checks are met before you press anything.
    Log: when a check does not pass, its detail has `rule: money ge 1` or `rule: bag-free-slots ge 1`. To prove a failed money check keeps no amount, add a `diagnostic: true` check `probe: money, op: le, value: 0`: its outcome has `rule: money le 0` and no `observed` (`plans/checkthat-1.1.yaml` does this).

18. **Your Hearthstone and combat.** Setup: a character whose Hearthstone is bound to an inn, near a weak enemy creature, and `build/plans/checkthat-1.1-probes-captures.ct` imported and started. Play it to "A check while you fight", the step before the last, then attack the creature.
    Check: "Your Hearthstone's place, out of combat" records a pass by itself before you fight, and "A check while you fight" records a pass by itself while you fight.
    Log: `[ct] step ct1101.state pass auto evidence matched` and `[ct] step ct1101.combat pass auto evidence matched`. The diagnostic outcome of ct1101.state has `rule: in-combat eq true` and `observed: false`.
19. **A call on a step you judge.** Setup: the same run, on "A call on a step you judge". Select Pass when both checks are met.
    Check: both checks are met as soon as the step opens, and Pass records a pass.
    Log: `[entries] called CheckThat.selftest.add: 5`, `[ct] step ct1101.call pass evidence matched` and `[ct] step ct1101.call captured sum=5`.
20. **A value from before a reload.** Setup: the same run, on "Keep the run's id". Type `/ct export`, close the box, then press Run on "The same run after a reload".
    Check: after the reload the card records "The same run after a reload" and "A value from an earlier step" as passed by themselves.
    Log: `[ct] step ct1101.export captured runid=<run id>`, then `[ct] resumed run <run id> after load` with the same id, and `[ct] step ct1101.carry pass auto evidence matched`. The run's attempt of ct1101.export holds `captures.runid`.

## 5. Categories and unit-test checks


Import `build/plans/selftest.ct` first (`/ct import`). It has 16 steps in five categories: Card and Run button, Log evidence, Facts, Unit checks and Lua errors.

1. **Pick categories.** On the start screen, clear the "Lua errors" box and press Start run.
   Check: the caption counts 14 checks. The bar has five segments. The unpicked segment stays dark. No Lua errors steps appear.
   Log: `Categories: overall blue` and `  errors: off (not picked), 0 of 0 done` in the `/ct log` report.
2. **Typed facts.** Type `/ct run self.typed`, then click Run on the card.
   Check: the card records Pass by itself and the progress count increases.
   Log: `[ct] step self.typed pass auto evidence matched`.
3. **Unit checks.** Type `/ct run units`. On each of the next three steps ("Compare numbers", "Check text and a list", "Check every report of a fact") click Run. On "Count exactly" click Run once, then wait 20 seconds. A second click makes its checks fail at once. Wait for the last steps.
   Check: the first three and the last three record Pass by themselves, "Count exactly" records Pass by itself when the 20 seconds are up, and the passed total increases.
   Log: `[ct] step self.compare pass auto evidence matched` (the same for `self.text`, `self.which`, `self.state`, `self.api.version`, `self.api.report`, `self.entry`) and `[ct] step self.exact pass auto evidence matched` and `[ct] step self.noerror pass auto evidence matched`.
4. **Add the error category and record an error.** Type `/ct run errors`. Wait 10 seconds on "No Lua error", then click Run on "Record a Lua error".
   Check: the run now includes Lua errors. "No Lua error" passes by itself after 10 seconds, and the card records the second step by itself. The game may show its error window. That is expected. Do it once with BugGrabber loaded and once with it disabled.
   Log: `[errors] recorded an error`, and `CheckThatDB.global.errors` ends with `CheckThat self-test error`. `[errors] handler current` without BugGrabber and `[errors] handler blocked` with it.
5. **Colors and words.** Press Fail on one step in the Card and Run button category.
   Check: the failed total increases. The Categories window (`/ct tracker`) and Home both show the failure.
   Log: `Categories: overall red` in the `/ct log` report.
6. **Rerun asks first.** Click the Categories control on the card. In the window, select **More** (•••) beside the failed category and choose **Rerun category**. Select Cancel, then choose it again and accept.
   Check: Cancel keeps all results. Accept reopens only the steps with results in that category.
   Log: `[ct] rerun card: <n> steps reopened`.
7. **Rerun failed steps.** Press Fail on a step in one category and on a step in another. In Categories, select **More** (•••) and choose **Rerun failed and unverified steps in all categories**. Accept.
   Check: the question says "Rerun the 2 failed or unverified steps?". Both failed steps are open again, and every step that passed keeps its result.
   Log: `[ct] rerun failed: 2 steps reopened`.
8. **Client error observation.** With BugGrabber disabled and the Lua errors category open, type `/ct selftest error`.
   Check: The game shows one test error when error display is enabled.
   Log: `[errors] observing client error frame` on supported clients and one `CheckThat self-test error` in `CheckThatDB.global.errors`.
9. **A stack for the first error of a step.** With BugGrabber disabled, open "Record a Lua error" and click Run. Play on for a minute.
   Check: the game does not slow down and shows no second error window.
   Log: `CheckThatDB.global.errorStacks` holds one line for the step, cut to 600 characters, and `/ct log` shows `Last error stack:`. The first line of the stack names the code that raised the error, not `Errors.lua`. Forever: no slowdown; the trim of our own frames is not yet confirmed in the game.
10. **Amber warning.** Disable BugGrabber and reload. Open "No Lua error" (`/ct run self.noerror`), then type `/run seterrorhandler(function() end); seterrorhandler = function() end` and wait two seconds. Reload afterwards.
    Check: the card shows the amber line "CheckThat cannot detect new Lua errors." above the countdown.
    Log: The report shows `handler: blocked` and no new `recorded an error` line.
11. **A failed step keeps its log lines and the check that failed.** Type `/ct run self.exact`. Click Run twice in a row.
    Check: the step records Fail (red) and the game stays responsive.
    Log: the failed attempt of `self.exact` in `CheckThatDB.global.runs` holds `excerpt` with the new fact lines (at most 20, each at most 200 characters), and `tools/ct.py report` prints them under the attempt. The outcome that failed also holds `rule`, `source`, `window`, `matched` and `hits` (each hit has `n` and `line`), and the report prints a `check` line and the lines that decided it, marked `>` in the excerpt. The run also holds `formatRev` (`10`, matching `Run.FORMAT_REV`) and `writerVersion` equal to the TOC version, and the finished attempt holds `formatRev`.

12. **Take a category out.** Start the self-test with every category. In the Categories window (`/ct tracker`), select **More** beside a category with no results. Choose **Remove from run**. Then open **More** beside a category with a passed step.
    Check: the first row turns grey and reads "not picked", and its steps no longer count. The second row has no Remove from run item.
    Log: `[ct] deselect <category>`.
13. **Many categories.** Run `build/plans/checkthat-0.16-picker.ct` with `build/plans/checkthat-picker-fixture.ct` (see the plan's preamble). Or import any plan with more than eight categories. On the card start screen, press Choose categories, clear one box on page 2, then close the window and press Start run.
    Check: the card says one category fewer is picked, the window pages its 14 entries with Previous and Next, and the run leaves out the cleared category.
    Log: `CheckThatDB` run `selected` has no entry for the cleared category.
14. **A key records a result.** Open Key Bindings, AddOns, CheckThat and set a key for Pass. Close the window, open a step on the card and press the key. Press it again after you hide the card with `/ct`.
    Check: the step passes and the card moves on. With the card hidden, a chat line says to open the checklist and no result is recorded.
    Log: `[ct] step <id> pass`.

15. **Open the steps of a category.** Press the plus button on a category row in the Categories window (`/ct tracker`). Click one of the steps that opened.
    Check: the steps list under the row, each with its result in words and a mark (passed, failed, open, not picked). The button turns into a minus. The card shows the step you clicked, and no result changes. A step of a category that is not picked shows "not picked" and a click on it does nothing. The minus button closes the list.
    Log: `[ct] tracker expand <category>`, `[ct] show step <id>` and `[ct] tracker collapse <category>`.

16. **A run tells an addon when it ends.** Type `/run CheckThat.OnRun("CheckThat", function(e, i) print("run " .. e .. " " .. tostring(i.reason)) end)`. Start the self-test, then click End run on the card and accept.
    Check: chat shows "run start nil" when the run starts and "run end ended" when you end it.
    Log: `[runevents] called CheckThat start` and `[runevents] called CheckThat end ended`.
17. **A last check sees an error from an earlier step.** Play the self-test to "Record a Lua error" and click Run. When the card shows "The run kept the error", type `/reload`.
    Check: after the reload the card records the step as passed by itself.
    Log: `[ct] step self.runerror pass auto evidence matched`.

18. **A plan with a pattern Lua cannot read.** Type `/ct import` and paste the string in `tests/fixtures/bad-pattern.ct`.
    Check: the import window says the plan is not valid and has a text pattern that the game cannot read. No plan appears on the card.
    Log: `import rejected: step w.1: pattern opens a capture it does not close` in the `/ct log` report.

## 6. Plan skills (no game needed)

These checks run in a coding agent, not in the game. Run `make install-skill` first. `make test` covers what code decides (bundle, `collect`, example plans, fixture data). These checks cover the conversation.

1. **One question per turn.** Ask the plan skill for a plan for issue #48 and answer each question. Do not give the scope up front.
   Check: the agent asks one question in each turn, says why, and gives a recommended answer. It skips what the repository answers and says what it assumed.
   Log: none; read the transcript.
2. **Simple steps.** In the same run, ask for a check that needs two actions, then ask once for one step that covers a sequence.
   Check: the first check becomes two steps. The second becomes one step with the note "Compound step, drafted on request."
   Log: none; read the plan files.
3. **One plan per character.** Say that two characters take part.
   Check: the agent drafts two plan files named `<name>.<role>.yaml`. Each preamble names the other file. A reviewer line names the partner file and a step ID. Both plans validate and compile.
   Log: `ct.py validate` prints ok for each file.
4. **Read a run back.** Run `python3 tools/verify_fixture.py <folder>`, then ask the verify skill to verify the plans and runs in `<folder>`.
   Check: step fx.1 is contradicted, fx.2 is unverified, fx.3 is not contradicted and fx.4 has no evidence. The tally set reads held, with "total 12" in both notes.
   Log: none; read the report.
5. **Two eligible runs.** Run `python3 tools/verify_fixture.py <folder> --ambiguous` and verify again.
   Check: the agent lists the two bank runs and asks which to use. It does not choose.
   Log: none; read the transcript.
6. **Load the plugin.** Run `make build-plugin`, then start `claude --plugin-dir build/plugin` in an addon repository. Type `/checkthat:plan`, then `/checkthat:verify`.
   Check: both commands exist and start their skill. With no PyYAML in `python3`, the skill prints the command that creates an environment and stops.
   Log: none; read the transcript.
7. **Offer at apply.** Finish the tasks of an OpenSpec change that alters a setting. Run `/opsx:apply` on it.
   Check: the agent offers the plan skill once and waits. It starts nothing if you decline.
   Log: none; read the transcript.
8. **Foundation plan.** Ask the plan skill for a plan to run before each release of an addon.
   Check: the agent asks "foundation or feature?" first, then asks for the pillars before it drafts a step. Every step suits one character of any class in one place. Steps that need more are named in the preamble.
   Log: `ct.py validate` on the plan prints ok and no wording warning; the plan has `purpose: foundation`.

## 7. Client census

Enable only CheckThat and CTProbe, reload and turn debug on with `/ct debug on` before step 1.

1. **Start a census.** Stand out of combat and type `/ct census`.
   Check: chat says the census started and tells you to wait.
   Log: `[census] started <build>`.
2. **Let it finish.** Wait for the next chat line.
   Check: chat says the census is complete and tells you to type /reload. No Lua error window shows.
   Log: `[census] values <n> strings <s> fields <f> nested <d> frames <r> templates <t> skipped <k>` with each count above 0 but skipped, `[census] returns <n> cvars <c> fonts <f>` with each count above 0, then `[census] done <build> <n> globals <m> tables <k> widget types <a> addon`, with `<a>` above 0 (CheckThat's own globals count there).
3. **Save it.** Type `/reload`.
   Check: the game reloads with no Lua error window.
   Log: `CheckThatDB.global.census` holds this build, `rev = 4`, `objTypes` names the type of `ChatFrame1` when it is not `Frame`, `returns` holds `IsPublicBuild`, `cvars` holds `minimapZoom`, `fonts` holds `GameFontNormal`, `tables` holds `rtable`, and it has no CheckThat global (for example `CheckThatDB`) in `globals`. `ct.py census` writes a manifest for it. A search of the manifest for the tester's character, realm and guild names finds none.
4. **Check the warning.** With RowCheck also loaded, type `/ct census`.
   Check: chat warns about other addons at the start and again at completion.
   Log: `[census] addons extra`.

## 8. Recording a call (CTProbe)

For checks 1–4, install only the toolkit’s `tools/ctprobe/CTProbe` folder. Log in and target an NPC. The remaining research checks use the full probe from a source checkout.

1. **Record a read-only call.** Type `/ctp record UnitLevel(target)`.
   Check: chat says CTProbe recorded the target's level.
   Log: chat line `record: UnitLevel(target) recorded, 1 values`.
2. **Refuse a call that acts.** Type `/ctp record BuyMerchantItem(1)`.
   Check: chat says the call is not a read-only call, and nothing is bought.
   Log: chat line `record: BuyMerchantItem is not a read-only call`.
3. **Keep your name out.** Type `/ctp record UnitName(player)`.
   Check: chat says it was recorded by type only.
   Log: chat line ends `by type only (it holds a personal value)`.
4. **Save.** Type `/reload`.
   Check: the game reloads.
   Log: in `CTProbe.lua`, `CTProbeDB.fixtures["UnitLevel(target)"]` holds the NPC's level, there is no `BuyMerchantItem(1)` entry, and `CTProbeDB.fixtures["UnitName(player)"].typeOnly` is true with no value. `<ct>/tools/ct recordings --src "<that CTProbe.lua>" -o <scratch folder>` writes `UnitLevel(target)` and lists `UnitName(player)` as left out.
5. **Measure the fake client's guesses (#298).** Install `tools/ctprobe/CTProbe` and `tools/ctprobe/!CTEarly`, log in and type `/ctp item 13262`.
   Check: within 6 seconds chat names the item events that came in, or says none came.
   Log: chat line `item 13262 (info): events ...`; `CTProbeDB.measure.items` holds the run with `cachedBefore` false and each event's `dt` and `frames`. Repeat with `/ctp item 17782 request` and `/ctp item 18563 continue`.
6. **Scan a tooltip.** Type `/ctp tooltip scan`.
   Check: chat says how many text lines the tooltip had before use, and which calls cleared it.
   Log: chat line `tooltip scan: N TextLeft and N TextRight regions before use; OnTooltipCleared on ...`; `CTProbeDB.measure.tooltip.steps`.
7. **Combat and Shift.** Press and release Shift four times, then fight a weak creature and leave combat.
   Check: chat says the modifier presses and the combat order were recorded.
   Log: chat lines `measure: modifier presses recorded` and `measure: combat order recorded`; `CTProbeDB.measure.combat.order` lists `PLAYER_REGEN_DISABLED` and `driver combat=on` with `lockdown` and `frame`.
8. **What is left.** Type `/ctp measure` after any chat line has come in.
   Check: chat says it is waiting for nothing.
   Log: chat lines `measure: ChatFrame1 is registered now for N of 70` and `measure: waiting for: nothing`; `CTProbeDB.measure.chat.reads` and `updateChatWindows` give when the registration was read and when UPDATE_CHAT_WINDOWS came.
9. **CheckThat's global for an earlier addon (#286).** Log out and in again.
   Check: chat shows a `!CTEarly` line about CheckThat for a frame made before AceAddon's and one made after.
   Log: `CTEarlyDB.runs` (in `!CTEarly.lua`) last entry: `frames.before.global`, `frames.after.global`, `nextFrame.global`, `atLogin.global` and `fileScope.aceFrame` false.
10. **Timers, stack text and fonts (CTProbe v14, #387 to #390).** Log in and type `/ctp measure`.
   Check: chat says the readings for timers, stack text and the virtual font are complete.
   Log: `CTProbeDB.measure` records `timers` (whether `C_Timer.After(0, fn)` inside a callback ran in the same frame or next), `debugstack` (path form and function text), and `virtualFont` (global font object from `<Font virtual="true">`). These replace the pending measurement rows in `docs/contracts.md`.
11. **TOC fields and chat window (CTProbe v14, #393).** On the same login, type `/ctp measure`.
   Check: chat says the readings for TOC fields and `ChatFrame1` are complete.
   Log: `CTProbeDB.measure.addons.checkThat` records `C_AddOns.GetAddOnMetadata` results across TOC keys and case variants; `CTProbeDB.measure.chatFrame` records `ChatFrame1` object type and registered `CHAT_MSG_` events.
12. **Game types in TOC lines (CTProbe v14, #406).** Copy `CTProbeGameType` beside `CTProbe` (from `tools/ctprobe`), log in, and type `/reload`.
   Check: the addon list shows `CTProbeGameType` loaded, with no Lua error window.
   Log: `CTProbeDB.measure.gameTypes.loaded` lists each game type whose file loaded (`standard`, `forever`, `camelot`, `mainline`, `classic`, `vanilla`, `tbc`, `wrath`, `cata`, `mists`, `nosuchtype`, `notstandard`). Replaces the wiki-sourced TOC game types note in `docs/contracts.md`.
13. **Shapes of undocumented calls (CTProbe v15).** Log in with only CheckThat and CTProbe enabled, type `/ctp shapes`, wait for the completion line, and type `/reload`.
   Check: within a few seconds chat says how many functions were recorded and asks you to reload, with no freeze or script error.
   Log: chat line `shapes: N functions recorded; /reload to save`; `CTProbeDB.shapes["<version>.<build>"]` holds `n` and `t` (type names and booleans only); `ct shapes --src <CTProbe.lua>` reports the client and count and writes `tools/clients/measured-shapes.json` with `args`, `n`, `types` and no game strings.
14. **Harvest items (CTProbe v15).** On the same login, type `/ctp harvest items 1 5000`, wait for the completion line, and type `/reload`.
   Check: chat says how many items were found out of 5000 and asks you to reload, with no freeze.
   Log: chat line `harvest: items 1 to 5000 done, N found. /reload to save them`; `CTProbeDB.harvest.items` holds static item fields and nothing personal; `ct recordings --src <CTProbe.lua> -o <scratch folder>` writes `<client>-items.json`.
15. **Measured return values (CTProbe v16).** On the same login, with only CheckThat and CTProbe enabled, type `/ctp values`, wait for the completion line, and type `/reload`.
   Check: within a minute chat says how many functions were recorded and asks you to reload, with no freeze or script error.
   Log: chat line `values: N functions recorded; /reload to save`; `CTProbeDB.values["<version>.<build>"]` holds templates with `n` and `v`, with personal strings redacted as `{ redacted = true, len = n }`; `ct values --src <CTProbe.lua> -o <scratch file>` reports the client, function count, and redaction count and keeps only census, harvest, or enum strings.
   On Forever with a prior build saved, use `/ctp values refresh` after the four numbered parts.
   Check: The scan shows its progress and asks for a reload when done.
   Log: `values refresh: done` and existing current-build readings remain in `CTProbeDB.values`.
   On each client, follow the [final collection checklist](https://github.com/NullStatBonus/wow-checkthat/blob/main/tools/ctprobe/finish.md) and type `/ctp finish`.
   Check: Chat asks for a reload when the readings are ready.
   Log: `finish: done; /reload to save` and `CTProbeDB.inventoryContext[build].calls`.
16. **Collect everything in parts (CTProbe v18).** Stand still in a city, out of combat, with only CTProbe loaded. Type `/ctp collect`. After each reload prompt (at most 10 parts on Forever, 5 on Era), type `/reload` and then `/ctp collect`. Run `/ctp collect status` once mid-run.
   Check: each part stops and prompts you to reload; `/ctp collect status` shows saved parts; a reload never restarts the run automatically; if Forever prompts you to open the talent window, press N once and close it; the final part announces completion; entering combat pauses collection and resumes after combat; no freeze, crash, or script error occurs.
   Log: `CTProbeDB.collect.running` is `false` and `part` equals `M`; `CTProbeDB.harvest.items`, `spells`, `spellflags` and `atlases` hold string-packed rows; `traits` and `itemclasses` are present; `CTProbeDB.measure.widgets.sections` lists nine sections; `shapes` and `values` hold their functions; no personal names, loadouts, ranks, or cursor coordinates appear; `ct recordings --src <CTProbe.lua> -o <scratch folder>` writes `<client>-items.json`, `-spells.json`, `-atlases.json`, `-spellflags.json`, `-traits.json`, `-itemclasses.json`, and `-widgets.json`.

## 9. One collection per client (CTProbe v19, #424)

Run each plan once on Classic Era and once on WoW Forever. Import it with `/ct import`, paste the compiled `build/plans/<name>.ct`, and select Start run. Install CTProbe and its companions (`CTProbeGameType`, `CTProbeLoD`, `CTProbeDepA`, `CTProbeDepB`, `CTProbeQuirks` and `!CTEarly`, folders under `tools/ctprobe`) with CheckThat and nothing else, and disable BugGrabber.

1. **The session collection.** Import `build/plans/collect-session.ct`, select Start run, and play the steps as the card says: the collection in parts (after each part, reload the game and press Run again, until chat says the collection is done), then one short action in the world for each step. Expect about 40 to 45 minutes on Classic Era and 60 to 70 minutes on WoW Forever. The screen may flash a menu, a popup or a window during one part: do not click it.
   Check: every step records Pass by itself. The card passes the version step first. A step that finds nothing waits, and you can skip an optional one (the tapped creature, the budget run).
   Log: `CTProbeDB.gapsStatus` holds a `true` flag for each gap of the session steps (for example `U6_hostile`, `I3_repair`, `W6_ReputationFrame`), `CTProbeDB.collect.stage` is 15 and `collect.running` is `false`, and the saved `CTProbeDB.gaps` hold the readings that `ct.py gaps --src <CTProbe.lua> --check` lists.
2. **The new character.** Create a new level 1 character, log in, import `build/plans/collect-fresh.ct` and select Start run. Play the steps as the card says: one command, one reload, and no long collection (about 5 minutes).
   Check: the card records Pass by itself after the reload, with no step that needs you to do anything in the world.
   Log: `CTProbeDB.gapsStatus` holds the flags of the fresh-character gaps (`U1`, `U2`, `U4`, `U12`, `S2`, `S3`, `I12`, `C5`, and `S5` on Era or `S4` on Forever) for this character only.
3. **The CheckThat checks.** Type `/ct debug on`, import `build/plans/collect-checks.ct` and select Start run. On "Error handler without BugGrabber" click Run (the game shows its error window), then play the rest as the card says.
   Check: the card passes the version step, shows that CheckThat offers the CTProbe command, records the error by itself, and on Forever the Run button stays away after a fight. Pressing Esc on the delete question closes only the question.
   Log: `[ct] plan commands offered: /ctp; not offered: none`, `[ct] plan command /ctp: SLASH_CTPROBE1 by CTProbe`, `[errors] handler current`, `[errors] recorded an error`, `CheckThatDB.global.errorStacks` with one line for the step (the diagnostic check shows whether our own frames are trimmed), `[ct] run delete asked <run id>`, and no `[ct] run button hidden` line on the Forever fight step.

## 10. Checkboxes, background steps, and read-only probes (1.4.0)

1. **Expect checkboxes.** Start a run whose current step has an `expect` list of two items, and click the first Expect checkbox.
   Check: the checkbox ticks visually and the card stays on the same step without recording Pass.
   Log: `[ct] step <id> expect 1 ticked`.
2. **Background step.** Start a run with one `background: true` step and one foreground step, trigger the background step's log line while on the foreground step, then end the run.
   Check: the card opens on the foreground step and does not jump when the background step passes.
   Log: `[ct] step <bg id> pass auto evidence matched`.

## 11. Widget observations (CTProbe)

Use the current development probe on each client while out of combat.

1. Type `/ctp behavior`.
   Check: the probe reports that it measured the controls.
   Log: `behavior measured:` and the click and edit counts.
2. Type `/reload`.
   Check: the game returns to your character.
   Log: `CTProbeDB.measure.behavior` retains the build and results. Compare the copied file with `ct behavior --src <file>`.

## 12. Live background results

Use a plan with a manual step and an independent background check. Open `/ct tracker`, expand that category and close the card. Keep the game UI visible.

Perform the action the background check watches.
Check: The tracker updates the step and its category count. The card stays closed.
Log: The background attempt has `by = "auto"`. The manual step remains current.

For a check that requires an addon loaded on demand, start with that addon unloaded. Keep the card closed.

1. Open the panel that loads the dependency.
   Check: The tracker still shows the manual step as current.
   Log: The background attempt has `at = "background"` after the next poll.
2. Perform the watched action.
   Check: The tracker marks the background check passed.
   Log: `step <id> pass auto evidence matched` appears in the debug report.

With an ended run on the card and an active run on the same character, keep the game UI visible.

Perform the action the active run watches.
Check: The card stays on the past result.
Log: The active run records the background pass. The ended run keeps its revision.

## 13. Selected row after reload

Before starting with no run open, type `/reload`.
Check: The game loads without an execution limit warning.
Log: The debug report shows `handler: off`. Check General.log for execution limit warnings at login and during the reload in step 2.

Use the [RowCheck example](../examples/RowCheck/README.md) on each client. Start the plan with the list unobstructed. The only RowCheck button should be **Select row 12**.

1. Click Select row 12.
   Check: The last row is selected and the card advances.
   Log: `[RowCheck] version=100` and `[RowCheck] selected=12`.
2. Press Run.
   Check: The list returns after reload.
   Log: `[ct] resumed run`, `[RowCheck] restored=12` and `row.saved` passes in the background. Check for `[errors] observing client error frame` and any execution warnings.
3. Look at the bottom row without scrolling.
   Check: The bottom line shows all of “Row 12 (selected)”.
   Log: `[RowCheck] selected=12` and either `[RowCheck] offset=191` or `[RowCheck] offset=192` in the final attempt. Compare the player's verdict separately.

For an open export taken before the visual decision, check that the handoff lists only `row.restore` under `pendingSteps`. It must leave the original run open. The finished export must contain the player claim and both position readings.

## 14. Focused review

For a diagnostic guide, run `ct verify-addon` with `--diagnostic-handoff DIR` on a plan with a scenario-linked default as its only offline blocker. Check that the guide lists the assumption, the command exits 1 and the report keeps `verified` false. Use the same focus checks below if player evidence is missing.

Use a handoff from `ct verify-addon --handoff` with one unresolved category and one unrelated category. Import its plan and leave no run open.

1. Paste the command for the other client.
   Check: The game asks for the correct client and no run starts.
   Log: No new run in `CheckThatDB.global.runs`.
2. Paste the command for this client.
   Check: The card opens the selected category. The tracker leaves the unrelated category unpicked.
   Log: The new run has the original `planDigest` and only the requested categories under `selected`.

## 15. Color conversion samples (CTProbe)

Use a development probe with the color fixtures on either client.

1. Type `/ctp record`.
   Check: chat shows how many calls the probe recorded.
   Log: `CTProbeDB.fixtures` includes green and black RGB samples and an HSV sample.
2. Type `/reload`.
   Check: the game returns to your character.
   Log: compare the saved `C_ColorUtil.ConvertRGBToHSV(0,1,0)` hue with the simulator's 120, black hue with −1 and HSV sample lightness with 0.375.

## 16. Item stack data (CTProbe)

Use the development probe with a cached Hearthstone on either client.

1. Type `/ctp harvest items 6948 6948`.
   Check: the probe reports that it finished reading items.
   Log: after the next save, the decoded item row for 6948 contains a positive integer `maxStack`, numeric `sellPrice` and string `itemDescription` from `GetItemInfo`.

## 17. Focused Forever readings (CTProbe)

Use only the development probe on Forever 1.60.1 build 71346 or 71427. Start out of combat with no other scan running. Run each missing check separately. Save with `/reload` before changing readers.

1. Type `/ctp gaps items` on a build with no complete item capture.
   Check: the probe reports 20,294 items complete or names the item still waiting for a reply.
   Log: `CTProbeDB.gaps` contains a complete I6 row only after all IDs answer. A stopped run retains `CTProbeDB.itemRefresh`.
2. Type `/ctp gaps nodes` on a class with talent trees.
   Check: the probe reports that it read the node lists or identifies the failed read.
   Log: the new S4 row contains specialization IDs, tree IDs and ordered lists. A failed read preserves the prior row.

## 18. Focused Forever groups (CTProbe)

Use the [Forever guide](https://github.com/NullStatBonus/wow-checkthat/blob/main/tools/ctprobe/forever-refresh.md) on 1.60.1 build 71346 or 71427. Enable the development probe before login. Start each command out of combat with other scans stopped.

1. On a solo character outdoors with no target, type `/ctp gaps baseline`.
   Check: the probe reports saved readings or names missing groups.
   Log: the current build and character hold up to 24 baseline records in `CTProbeDB.gaps`.
2. Type `/ctp gaps watch`.
   Check: chat identifies watch mode and says C7 is off.
   Log: `CTProbeDB.gapsScenes` is off. Only the selected scene readers run.
3. With the watch active, open a nonempty loot window without auto-looting.
   Check: the items stay in the loot window.
   Log: the watch holds the opening observations until the window closes.
4. Close the window without taking an item.
   Check: the loot window disappears.
   Log: I9 has ready, opened and order from the same window. Further closes leave it intact.
5. On the main character with the watch active, open Reputation at the top of the list.
   Check: the list keeps its current layout.
   Log: W6 records the template sequence in rowKinds without faction names.
6. With a living friendly NPC already selected, type `/ctp gaps watch`.
   Check: the NPC stays selected. U6 confirms a saved reading or explains why it needs a different target.
   Log: `CTProbeDB.friendlySelection` keeps the observed pair of reactions and selection results for reaction 5. The first U6 reading stays intact.
7. On a level 1 character, type `/ctp gaps starter`.
   Check: the probe reports saved readings or names missing groups.
   Log: the level 1 character holds up to five starter records.
8. After the main and starter checks, type `/ctp gaps`.
   Check: each missing step 12 command appears once. Completed main checks do not request a new character.
   Log: compare the pending IDs with `ct gaps --check` after saving.

## 19. Separate Forever readers (CTProbe)

Use Forever 1.60.1 build 71346 or 71427 outside combat. Follow the [collection guide](https://github.com/NullStatBonus/wow-checkthat/blob/main/tools/ctprobe/forever-refresh.md) for companion setup and save points. Run only missing groups.

1. With CTProbeLoD checked for this character, type `/ctp gaps companions`.
   Check: chat reports saved results or asks for a reload and repeat. If disabled, chat tells you to enable CTProbeLoD.
   Log: H1, H2, H3, H5 and H7 appear after the required reloads.
2. Type `/ctp gaps catalogs`.
   Check: chat reports saved results or identifies a missing group.
   Log: M4, C3, M3 and M17 use the current build.
3. Type `/ctp gaps widgets`.
   Check: the scan finishes after the animation.
   Log: W7, W11, W10 and W9 use the current character.
4. Type `/ctp gaps timing`.
   Check: the scan finishes in about 22 seconds.
   Log: M16, T1, T4 and P9 have separate results.
5. On a level 1 character with default keys, type `/ctp gaps bindings`.
   Check: the scan finishes without changing any keys.
   Log: C5 contains the binding rows.

## 20. Focused Forever slots and links (CTProbe)

Use Forever 1.60.1 build 71346 or 71427 outside combat with a level 10 character. Leave one action slot empty. Put a ready Hearthstone in the first backpack slot for the item check.

1. Type `/ctp gaps slots`.
   Check: the probe reports saved readings or names the missing group.
   Log: S1 and S11 record cooldown and spellbook results. U9 records the lookup result without the GUID.
2. Type `/ctp gaps links`.
   Check: chat confirms completion only after all links are available.
   Log: I20 has 18 ordered samples and zero misses.

## 21. Focused Forever widget and tooltip readings (CTProbe)

Use Forever 1.60.1 build 71346 or 71427 outside combat. Close all panels and menus. Use the [collection guide](https://github.com/NullStatBonus/wow-checkthat/blob/main/tools/ctprobe/forever-refresh.md) for save points and prerequisites.

1. Type `/ctp gaps contracts`.
   Check: the scan finishes without taking keyboard focus.
   Log: W19 contains the protection tuple. W23 contains 215 calls on 14 types.
2. Type `/ctp gaps templates`.
   Check: the scan finishes without opening any window.
   Log: W12 contains 53 separate errors.
3. Type `/ctp gaps controls`.
   Check: the test menu closes by itself.
   Log: W15 contains the dropdown events and three slider results.
4. Type `/ctp gaps panel`.
   Check: the test panel closes by itself.
   Log: W24 contains the panel state before, during and after display.
5. With no active encounter, type `/ctp gaps editmode`.
   Check: the probe asks you to open Edit Mode.
   Log: the probe has no new I17 result yet.
6. Open Edit Mode within one minute.
   Check: the probe reports the result without changing your layout.
   Log: I17 contains both snapshots and the readOnly flag.
7. With Edit Mode closed, type `/ctp gaps cache`.
   Check: the scan finishes with no tooltip left on screen.
   Log: I4 records failed item events. T2 records the uncached link and ID.
8. With four equipped items, two items in the first 16 backpack slots and a helpful effect, type `/ctp gaps tooltip`.
   Check: the probe reports the result and hides its tooltip.
   Log: T3 records line shapes without tooltip text.
9. Type `/ctp gaps helpers`.
   Check: the scan finishes without an error window.
   Log: M7 records secureCallFunctionError and skips invalid function targets.


## 22. Forever build change (CTProbe)

Use a private copy of the previous save. Start outside combat on Forever build 71427.

1. Type `/ctp gaps items` if the item reading is missing.
   Check: the scan starts from the first item after a build change.
   Log: CTProbeDB.itemRefresh.build is 1.60.1.71427 during the scan. Completed I6 readings stay under their original build.
2. With the scan stopped and an item in your bag, type `/ctp gaps character`.
   Check: three readings finish in about three seconds.
   Log: U1, S3 and I14 use the running build.
3. After saving, type `/ctp gaps play` on a level 10 character.
   Check: chat confirms play mode. C7 lists missing chat types or confirms completion. A black hover box appears unless you already used it on this build.
   Log: follow the [additional scenes](https://github.com/NullStatBonus/wow-checkthat/blob/main/tools/ctprobe/forever-refresh.md#additional-scenes-for-a-new-build) to record U8, U10, I10, C7, W17, W18 and W22.
4. Wait for a missing public chat type to appear in the first chat window.
   Check: CTProbe confirms a unique match or explains the first missed event of that type. A missed event stays pending.
   Log: CTProbeDB.log shows the C7 type. A reader failure omits the error text. CTProbeDB.gaps holds its line structure. The preview lists any chat types still missing on that build.

## 23. Focused scene readiness (CTProbe)

Use the [Forever guide](https://github.com/NullStatBonus/wow-checkthat/blob/main/tools/ctprobe/forever-refresh.md) during an existing watch. Check only missing scenes.

1. Open the character bank.
   Check: the bank window opens.
   Log: I7 contains BANKFRAME_OPENED.
2. Swim below the surface until the breath bar appears, then surface immediately.
   Check: the breath bar starts to refill.
   Log: I18 contains BREATH. A fatigue timer alone leaves this check open.
3. During a watch, open a vendor conversation that also lists a quest.
   Check: if the quest-only menu is still missing, chat explains that the vendor choice counts as an option.
   Log: I13.options contains a nonzero option count and a quest count. I13.quests remains unchanged.

## 24. Forever selection and Macros

On Forever 71427 use CheckThat and the updated CTProbe. Start the Forever selection and Macros plan out of combat with Macros closed and no target. Either action can come first.

1. Open Macros from the game menu.
   Check: The window opens and the Macros card advances automatically.
   Log: CTProbeDB.foreverPlan.macros records shown, parent, loadedBefore, sawLoad, loadedAfter and finished.
2. Target a friendly NPC with a yellow circle that you cannot attack.
   Check: The card passes automatically when the selection qualifies. Skip it if no such NPC is available.
   Log: CTProbeDB.foreverPlan.yellow contains both reactions, selection types and colors.

The final error check runs automatically. After it finishes, reload to save.

## 25. Forever friendly target recapture

On Forever 71427 use CTProbe with the earlier target save. Clear your target and type `/ctp gaps selection`.

1. Target a friendly NPC with a yellow circle that you cannot attack.
   Check: CTProbe reports one reading saved.
   Log: CTProbeDB.selectionCalibration holds the first pair for this build.
2. Target a friendly NPC with a green circle.
   Check: CTProbe reports both readings complete.
   Log: After reload, the build has keys 4 and 5 with both reaction directions and no conflict flag.

## 26. Passive event window

Use CTProbe on Era or Forever during normal play. No purchase or other game action is required.

1. Type `/ctp eventtypes on`.
   Check: CTProbe says listening is on. An unavailable event can appear separately.
   Log: CTProbeDB.eventTypeSessions records registration results for this build.
2. Type `/ctp eventtypes off`.
   Check: CTProbe says listening is off and shows recorded, dropped and related counts.
   Log: After reload, the window contains only this interval. Earlier signatures remain in CTProbeDB.eventTypes.

## 27. Workflow observation window

Use CTProbe on either client in the open world, outside combat. No match, purchase or trade is required.

1. Type `/ctp evidence on`.
   Check: CTProbe says evidence and event listening are on.
   Log: CTProbeDB.observations has the current build and an idle reading when available.
2. Type `/ctp evidence` after normal play.
   Check: CTProbe shows sample, skip and error counts.
   Log: The current window keeps only bounded workflow samples. CTProbeDB.eventTypeSessions holds separate passive counts.
3. Type `/reload`.
   Check: The interface reloads and collection stops.
   Log: The saved window remains available to the offline reader. The next session needs a new opt-in.

## 28. Author recorder and completed runs

For these checks use the toolkit’s CTProbe folder, CheckThat and RowCheck. Use a fresh test profile. Import the RowCheck plan from the [verification guide](verification.md). Keep the generated focus command.

1. **Check the recorder.** Type `/ctp`.
   Check: Help offers recording and behavior checks. No collection starts.
   Log: `CTProbeDB.collect` and `CTProbeDB.gaps` remain absent on a fresh profile.
2. **Check the timing sample.** Out of combat, type `/ctp behavior`.
   Check: A message confirms that the timer readings finished.
   Log: After saving, `CTProbeDB.measure.timers` holds both timer readings.
3. **Start after completion.** With all selected RowCheck cards answered, paste the same focus command.
   Check: A new run starts. The earlier results remain in history.
   Log: The saved runs have different IDs and the same plan digest.

## 29. Optional browser review

Use the [browser review example](visual-setup.md#optional-browser-review) with the matching toolkit. Use synthetic data only.

1. Open the saved timeline and select the row restoration step.
   Check: the selected row is in view and the client matches the chosen run.
   Log: The selected run in `scenes.json` includes the restoration step and its scene.
2. Open the private URL for a paused test and click the selection control.
   Check: the scene shows the result of the selection.
   Log: After the test resumes, `input.json` contains the click before the resume event.
3. Click **Resume test**.
   Check: the Lua assertions pass and the input recording replays the selection.
   Log: Both the interactive command and the replay exit with code 0.

## 30. Shared player windows

Run this coordinated check on Classic Era and WoW Forever at 100% game UI scale. Use a character without an important active run. Type `/ct debug on`, then `/ct import` and paste `build/plans/checkthat-picker-fixture.ct`. This check explicitly asks you to select **Start run**. Mark step 1 **Fail** on purpose and leave step 2 open. Skip the key check if you have no verdict key bound. Open settings from the card and keep the windows open where the next check needs them. Repeat the overlap check at 75% game UI scale.

1. **Compact navigation.** Resize Settings to a narrow window.
   Check: the page selector remains usable. Home, Plans, Appearance, Advanced, Profiles and About stay in order. Open Advanced and switch between Runs & macro, Self-check and Debug. Only the selected tab’s controls should appear.
   Log: on-screen check.
2. **Draft cancellation.** In the Size number field on Appearance's Card tab, type a different valid value. Press Escape.
   Check: the saved value returns. Your checklist remains on the same step.
   Log: no new `setting card.scale` line.
3. **Sound sample.** With Silent selected under Sound cue, press Play.
   Check: no sound plays and the result-sound setting stays as you left it.
   Log: no sound line for preview.
4. **Independent expansion.** In Categories, press the plus button on a category other than the current one.
   Check: the steps appear indented under their category with a line between checks. The window grows until it reaches its height limit. A scrollbar appears only if the rows no longer fit. The current card and its results stay in place.
   Log: `tracker expand <category>`, no verdict or step change.
5. **Result filtering.** Open Results from the card Menu. Select Needs review.
   Check: the totals still cover the whole run. Each check has its own row with a written verdict. Select the failed step to read its full result. Passed and untouched steps are absent.
   Log: run and attempt records do not change.
6. **Keyboard focus.** Choose Focus actions in Results and press Right.
   Check: focus moves to the next footer button without exporting or closing the window.
   Log: no run result changes.
7. **Release focus.** Press Escape with a footer action focused.
   Check: focus leaves the buttons. Results stays open.
   Log: no run result changes.
8. **Overlap.** With Settings and Results still open, type `/ct log`.
   Check: the report opens above both windows with readable text and reachable controls at each UI scale.
   Log: on-screen check.
9. **Input guard.** With the report open, press the verdict key.
   Check: the active step keeps its result and the report stays open.
   Log: no new step verdict.
10. **Exact copy.** Use Ctrl+A then Ctrl+C in the report.
    Check: when pasted into a local editor the report contains every line and the same text.
    Log: retain the copied report for each scale and client.
11. **Return.** Press Escape in the report window.
    Check: Results returns with its filter and selected row.
    Log: no new verdict.
12. **Cancel destructive action.** Open the confirmation with `/ct log clear`. Select Cancel.
    Check: the debug report still has its earlier lines. Results and the active run remain available.
    Log: no clear or run change.
13. **Provider report.** Open **Settings → About** and inspect the **Libraries** table.
    Check: the addon and the embedded and active library versions appear inline.
    Log: retain the matching `/ct log` library section.
14. **Combat guard.** The picker fixture has no Run button. Use a command step when available, such as the first step of the built-in self-test. With Run visible, enter combat.
    Check: Run is unavailable and returns after combat.
    Log: no conflicting verdict or protected action.

15. **Menu toggle.** With the card menu open, click **Menu** again.
    Check: the menu closes. The current step and verdict controls stay in place.
    Log: no new verdict or confirmation.
16. **Movement.** With Categories open and no text field selected, press a movement key.
    Check: your character moves. The current step stays selected.
    Log: on-screen check.

17. **Category actions.** On a category with an open step, select **More** (•••).
    Check: the menu opens beside that row. Your current step and page stay the same.
    Log: no new `show step` or verdict.
18. **Dismiss.** Press Escape.
    Check: the menu closes. Categories stays open.
    Log: no new verdict.
19. **Jump.** Select the title of that category.
    Check: the card shows its first open step. Results stay intact.
    Log: `show step <id>`.
20. **Typing.** With Categories still open, type a short draft in chat.
    Check: the text appears in chat. Discard the draft before the next check.
    Log: no new verdict.
21. **Note guard.** With an unsaved note on a manual step, type `/ct next`.
    Check: CheckThat asks you to save or cancel. The step and draft stay in place.
    Log: no new verdict or step change.
22. **Save and discard notes.** Select the red × beside the field. Add a new note and press Enter. Reopen it, change the text and press Escape. Reopen it once more, edit and select the green checkmark.
    Check: the × and Escape discard only the draft. Enter and the checkmark save the note. The same step stays open.
    Log: no new verdict.
23. **Command clipping.** On a long step with an allowed command, scroll the first command out of view.
    Check: Run disappears. No button stays where the command used to be.
    Log: no blocked action.
24. **Command return.** Out of combat, scroll back to the first command.
    Check: Run returns beside the correct command.
    Log: no blocked action.
25. **Popups follow the theme.** On Appearance, choose the Black theme. Open the card menu, the filter and a row's **More** (•••) menu in Categories, the filter in Results, the selector on Home and `/ct import`.
    Check: each menu and the paste box are black. The text is easy to read.
    Log: on-screen check.
26. **Settings question.** On **Settings → Plans**, select **Unload plan**. Do not confirm yet.
    Check: a black question opens. It shows no "Unavailable" text.
    Log: no plan change.
27. **Keep the plan.** Select **Cancel**.
    Check: the plan is still in the list.
    Log: no plan change.

Save the session at normal logout. One `/reload` at the end also works if the reviewer needs the data immediately.

**Author evidence.** Use the packaged addon for both client runs. Record the ZIP runtime checksum and test with and without a peer library provider, including both load orders. Compare each copied report to its source snapshot, including Unicode and line breaks. Check settings, selected run, steps, attempts and captures before and after Cancel, reload and profile changes. For Profiles, inspect the six controls at wide and narrow sizes. Verify a single prompt and one operation per accepted Switch, Reset, Copy or Delete, and no changes on cancellation or stale confirmation. With only the Profiles helper missing, check that Profiles explains its unavailability and the other pages still open. With only an older provider available, check for a local error and no alternate settings window. Record any unverified opacity, font fit, focus, or overlap separately. The offline tests do not establish native appearance or keyboard behavior.

## 31. Lua error coverage

Run this on Classic Era and WoW Forever with only CheckThat enabled. Type `/ct debug on` first.

1. Type `/ct checkerrors`.
   Check: the chat says that CheckThat received the test error. The game may show the error.
   Log: `errors error check: received, coverage confirmed`, and no new line in the error list.
