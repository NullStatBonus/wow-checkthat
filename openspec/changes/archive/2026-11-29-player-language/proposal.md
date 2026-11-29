## Why

Issues #312 to #331 found card, chat and settings text that testers misread: one word for two controls, internal words ("digest", "contradicts", "entry points"), repeated words, hints that send the tester to the wrong debug switch, and unverified reasons the card could not explain.

## What Changes

- The card header control says **Menu**, so **Run** names only the step's command button (#312).
- The finished-run button says **Start screen** (#313).
- Pass, Partial, Fail and Skip show a one-sentence tooltip (#314).
- The checks heading says **Automatic checks** (#315); an automatic result says "Recorded: Pass (by CheckThat)" (#316); a deferred check says "(checked when the step gets its result)" (#317).
- The unverified line explains every reason Evidence gives, and an unknown one points to `/ct log` (#318). The debug-log hints name the addon under test (#319).
- `/ct pass` and the other result commands print whole sentences, with no repeated or internal word (#320).
- The Categories window says "does not apply" for a class or profession step (#321).
- A result press during the pause says it recorded no result (#322). The macro message names `/macro` (#323).
- The start screen puts what a plan reads and what it runs on separate, shorter lines (#324).
- The finished-run text leads with `/reload` (#325).
- Settings: the Open run question (#326), the other-character message names the character (#327), the Plans page says ID (#328), the login self-check label and help (#329), the About line (#330).
- The import hint names the Choose a plan list (#331).

## Capabilities

### Modified Capabilities
- `test-runner-ux`: card labels, headings, the unverified line, the start screen notes and the finished-run screen.
- `addon-settings`: Plans page, Advanced and About text, Open run messages.
- `slash-interface`: the result line.
- `test-categories`: the step word for a step that does not apply.

## Impact

`CheckThat/UI/Card.lua`, `CheckThat/Model/App.lua`, `CheckThat/Core/Slash.lua`, `CheckThat/Options/Options.lua`; tests in `test_card`, `test_app`, `test_slash`, `test_options`, `test_tracker`, `test_smoke`; `README.md`, `DESIGN.md`, `docs/features.md`, `docs/test-plan.md`. No saved data, plan format or export changes. Saved keys (`loginCheck`) and debug log lines keep their names.
