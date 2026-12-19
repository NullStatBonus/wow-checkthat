# Revise after a run

Read this file when the author has already run a plan in game and wants to diagnose failures or revise the plan. Never edit addon code unasked.

## 1. Read the verify report first

Collect and read the run using `ct-verify` commands:

```sh
$PY $CT/tools/ct.py report --failed-only --dest <evidence> --addon-src <addon folder> --plan <plan file>
```

(Pass `--expect-version <addon version>` when `--addon-src` is not at hand.)

- Relay every `warning:` before reading any step.
- Match client, build and plan digest against existing evidence first. Use older runs for diagnosis only. Recheck the compiled import offline before requesting only the unresolved live observations.

## 2. Classify each failed, unverified, or contradicted step

Inspect each step with `$PY $CT/tools/ct.py show <run> <step> --dest <evidence>` (attempts, `rule`, `hits`, `excerpt`, error stacks):

- **Plan fault.** The step asserts its own result line; the log was unreadable (debug off, wrong log source or path); the pattern is stricter than the addon's actual line (a hit shows a near match); `scope` is wrong; `timeout` is too short; step order or `expect` text misled the tester; a manual step's Run button moved the card.
- **Addon fault.** The rule is right and the evidence contradicts it: a forbidden line appeared, a state check failed, or a Lua error from the addon fell inside the step.
- **Cannot tell.** Say so and ask the author. Do not guess.

## 3. Edit only plan faults and keep step IDs put

- **Step ids stay put.** A step id is a key (`ct.py diff` and `trend` track steps by id). Never renumber or rename an existing id: append new steps with new ids and retire steps by removing them.
- Re-run the handoff gate in `SKILL.md`, including `ct check-plan --visual` for `ct: 2`.
- Replay the revised plan against the real failing run:

```sh
$PY $CT/tools/ct.py replay <plan> --run <run id> --dest <evidence>
```

This judges every log and fact check against the real game log (catching wrong line order or reworded lines that `replay-flow` cannot see). Fix every failure before asking for another in-game run. Note that a pass proves only checks that read the whole log: window-scoped checks (`absent`, `exactly`, `max`, `missing` fact) and state probes are "not judged offline".

For a reproduced numeric fact failure, use the original plan that matches the collected run. Save a regression fixture in a new folder and replay it without the full saved variables:

```sh
$PY $CT/tools/ct.py replay <original plan> --run <run id> --dest <evidence> --expect-version <addon version> --fact <step id> <key> --save-fixture <new folder>
$PY $CT/tools/ct.py replay <original plan> --sv <fixture folder> --fact <step id> <key>
```

Review the minimized fixture before sharing. See `$CT/docs/verification.md`.

State which plan version the run used and which plan version you now hand over.

## 4. Next steps and summary

Update the review file and keep stable IDs. Recompile and repeat `ct check-plan` on the affected set after any change. For `ct: 2`, include `--visual` and use the same private media. Inspect each client's rendered results. Use the smallest route from the current evidence. Never reuse earlier captures across runs or ask for a second trip to confirm an already recorded result.

Tell the author what to do next:
- **Addon faults only (plan unchanged):** fix the addon, `/reload`, then `/ct rerun failed` in the same run.
- **Plan changed:** import the new plan and start a new run (the old run belongs to the old plan digest). `/ct run <category>` limits it to the failing areas.
- **Compare runs afterward:** `$PY $CT/tools/ct.py diff <old run> <new run> --dest <evidence>` shows `fixed`, `regressed`, or `not-comparable` (treat `not-comparable` as unknown, not fixed).

Report three lists:
1. **Plan faults fixed** (step id, what changed)
2. **Addon faults** for the author's code (step id, evidence)
3. **Unknown steps**
