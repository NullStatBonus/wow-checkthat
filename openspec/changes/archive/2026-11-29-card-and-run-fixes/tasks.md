## 1. Auto step with a closed card (#345)

- [x] 1.1 `Card.Refresh` restarts the settle loop when the card is shown or an auto step is current; fix the two stale comments.
- [x] 1.2 Test in `tests/test_card.lua`: close the card on a manual step, let the loop stop, `/ct pass` into an auto step, and the step settles; a second test checks the timeout still records with the card closed.

## 2. Rerun chat line (#349)

- [x] 2.1 `Card.ConfirmRerun` prints the title `App.RerunCount` already escaped; test with a colored title in `tests/test_card.lua`.

## 3. Finish sound at run start (#354)

- [x] 3.1 `App.JudgeAtStart` passes whether the judged run has an open step; the hook plays `Sound.For("pass", "auto", complete)`; test in `tests/test_sound.lua`; `docs/features.md`.

## 4. Picker opacity (#355)

- [x] 4.1 `Card.ApplyAppearance` calls `Picker.Appearance`; test in `tests/test_card.lua`.

## 5. Remove plan in Settings (#350)

- [x] 5.1 `App.RemovePlan` clears the plan, a matching `pendingStart` and `lastImport`, and logs `plan removed <addon>`; Options clears a matching pick and refreshes the card; test in `tests/test_options.lua`; `docs/features.md`.
