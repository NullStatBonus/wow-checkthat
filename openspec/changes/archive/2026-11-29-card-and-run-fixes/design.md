## Decisions

- **#345: Refresh restarts the loop.** Every path that changes the current step ends in `Card.Refresh` (the card buttons, keys, `/ct pass` through the slash `verdict` dep, auto results). So `Card.Refresh` calls `kick()` when `card:IsShown() or openAuto()`. `kick` already does nothing while the loop runs, and `tick` still stops itself when neither holds, so a hidden card with no auto step keeps no timer.

- **#354: the judged run decides.** `JudgeAtStart` passes `Run.CurrentId(run) == nil` for the run it judged. Its callers (start, category select, rerun) all judge the run `App.Current()` returns today, so the two agree; reading the judged run keeps it right if a caller ever judges another run.
- **#350: `App.RemovePlan` keeps `ui.recent`.** The button's help says runs and results stay, and the plan stays importable from the list; `App.ClearPlan` is the path that also forgets it. The card's own refresh hides the picker when the Start screen goes.
- **#349: escape once, where the text is made.** `App.RerunCount` already returns the title escaped for chat, so the card prints it as is.

## Non-Goals

- The picker does not follow the scale setting (#355 notes it). That is a new behavior, not this fix.

- A loop that runs without a built card. `openAuto` needs the card's state; a player who never opened the card has no run to advance by slash command into an auto step without `/ct` building it first.
