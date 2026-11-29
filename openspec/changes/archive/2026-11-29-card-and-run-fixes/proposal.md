## Why

Five small addon bugs found in review, all on the card and run paths:

- #345: the auto-settle loop stops when the card is closed on a manual step and nothing restarts it. A run advanced by `/ct pass`, `/ct skip` or a macro then sits on an auto step that never settles or times out until the player opens the card.
- #349: the Reopened chat line after a rerun escapes a category title twice, so a title with a color code shows doubled pipes.
- #354: start-time passes that finish the run play `chime-up` instead of `finish`.
- #355: opacity changes do not reach an open category picker before a run is drawn.
- #350: removing a plan in Settings does not refresh the card or write a log line.

## What Changes

- `Card.Refresh` restarts the settle loop when the card is shown or an auto step is current (#345).
- `Card.ConfirmRerun` prints the title once escaped (#349).
- The start-time batch plays `finish` when it settles the run's last open step (#354).
- `Card.ApplyAppearance` repaints the picker too (#355).
- `App.RemovePlan` removes a plan for the Settings button: it clears the plan's Start screen, redraws the card and logs `plan removed <addon>` (#350).

## Capabilities

### Modified Capabilities
- `run-evidence`: an auto step settles with the card hidden, also when the card was closed before the step opened.
- `result-sounds`: start-time passes that finish the run play `finish`.
- `addon-settings`: Remove plan clears the plan's Start screen and logs the removal.

## Impact

`CheckThat/UI/Card.lua`, `CheckThat/UI/Sound.lua`, `CheckThat/Model/App.lua`, `CheckThat/Options/Options.lua`, `tests/test_card.lua`, `tests/test_sound.lua`, `tests/test_options.lua`, `docs/features.md`. Addon code: a patch bump at archive, held until the release is asked for. No saved-variable, plan or export format changes.
