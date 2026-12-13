# Plan shapes

Read this file only when drafting a **foundation plan**, a **plan set by area**, or a **multi-character role set**.

## Foundation plans (`purpose: foundation`)

A foundation plan is the release gate: a tester runs it on each client before each release.

- **Pillars first.** Identify the pillars that every feature depends on. Name each pillar with its real-game risk only: what a unit test or the offline block cannot catch (a missing or differently shaped game call on one client, a real event that never reaches the handler, shipped data or position mismatch, a call that succeeds but draws nothing, a window with no id or position, saved data lost on `/reload`, a Lua error on either TOC). Use the agreed critical surfaces. Ask only if their priority is unclear.
- **One character.** Any class, any level, no profession, in one stated place (for example a capital). One run per client. The preamble lists these assumptions.
- **What leaves the gate.** Any step that needs a class, profession, place, dungeon, fight, or another addon is not foundation. Move it to a feature plan, the `offline:` block (with a recorded call), or a unit test. Name each excluded item and where it went in the preamble so the author accepts the gap knowingly.
- **One step per pillar (8 to 12 steps).** One section per pillar, titled with the pillar's name, with one step (at most about two). `validate` warns above 12 steps.
- **Auto by default.** Keep a player step only for what is drawn or heard, and for the surface the author named as critical.
- **Real wiring.** Use a reversible test-settings mode to cross a real threshold without spending money or consuming items. If only a transaction can trigger it, test it offline and document the remaining risk in an optional feature plan.
- **Restore settings.** Verify the test-settings-off step restores the actual starting values, including debug and sampling flags. Give recovery instructions for an interrupted run.
- **Bookends.** Keep the version step first. End with test-settings off (when used) and a no-Lua-error step (`errors` source with `scope: run`).
- **Foundation review.** Before handoff, verify and report: every step the stated character cannot do, every pillar with no step, and every pillar with more than about two steps.

### Player side effects

Make the foundation repeatable and zero-spend. Walk through every command, button, automatic callback and reload twice, starting with existing saved state. Check whether the first run changes the second. Record what persists and how to undo it. Do not require a fresh profile, empty history or prior test run.

Keep purchases, sales, fees, item consumption, exports, sampling sessions, destructive resets and changes to saved data out of the mandatory path. Check for implicit writes such as enabling a sampler when a panel opens. Use read-only observations or isolated fixtures. If live evidence is essential, offer a separate opt-in feature plan with prerequisites, spending limit, privacy implications, stop condition, cleanup and proof of restoration. Never require an export when the saved run already supplies the evidence.

For example, open a merchant window and verify the addon displays a price. Model the purchase, balance change and insufficient funds offline. Reserve a real purchase for an explicitly approved live probe. The next foundation run must work with the same inventory and balance.

## Feature plans (`purpose: feature`)

A feature plan goes deep on one feature when it is developed or changed, not before every release.

- Cover edge and negative cases, each client in scope, any roles needed, and combat or instances when the feature touches them.
- State any staged character requirements (class, profession, place) in the preamble, and use `requirements` with `class` / `profession` and `unmet: inapplicable` on character-specific steps.
- Follow the repository's retention convention. Ask only if retirement is undecided.

## Plan sets by area

When the essential steps of a feature plan exceed 25, split the scope into a set of plans by area (for example `<name>.core.yaml`, `<name>.ui.yaml`, `<name>.compat.yaml`). The same character runs them one after another. A set by area is never the release gate (the foundation plan is).

- Each plan has its own version step, setup step, and final no-Lua-error step (`errors` source with `scope: run`, so it sees only errors from that run).
- Section IDs and step IDs do not overlap across plans in the set: give each plan its own section range.
- Each preamble names every partner plan file and says to run all of them when the feature changes. Say "before each release" only when the author asks for it.
- Starting a run uses the last plan imported for that addon. Tell the author to import, start, and finish each plan before importing the next.

## One plan for each character role

When checks need data or actions from more than one character, draft one plan per role. See `keepthat-tally.bank.yaml` and `keepthat-tally.alt.yaml` beside this file.

- Name each role in one short word. There is no limit on the number of roles (two is common).
- File names are `<name>.<role>.yaml`.
- Each plan is runnable by its character alone. No step asks the player to log in as another character.
- Step IDs stay stable and carry a per-role prefix.
- Each preamble names every partner plan file and says to run all of them before verifying.
- Put a `reviewer` line on the step that completes a comparison (in the last role's plan; earlier role plans need none). It names the partner file(s), the step IDs to compare (`<file> step <id>`), and the relationship that must hold. The `ct-verify` skill reads it.
- Compare nothing in game; comparison happens afterward from collected results.
- Tell the author to import and start each role's plan on its own character before importing the next.
