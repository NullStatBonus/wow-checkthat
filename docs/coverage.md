# CheckThat — Offline coverage

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

**CheckThat provides modeled or measured answers for 99.98% of weighted addon usage on both Classic Era and Forever.** Every API or data name in the headline categories used by at least three addon families has one of those answers. Event delivery is measured separately.

The table is a historical snapshot. The Forever harness now uses [71619](contracts.md#forever-build-71619). Measurements from 71427 retain their original build and earn no current-build credit.

This snapshot covers what the scanned addons call or read at offline level 9. A rarely used API can still be critical to your addon. For a release decision, [check your own scenarios](#check-your-addon).

## What the simulator answers

| Usage sample | Classic Era 1.15.9.71313 | Forever 1.60.1.71427 |
| --- | ---: | ---: |
| Addon families scanned | 54 | 53 |
| Modeled or measured, weighted | **25,420 / 25,424 (99.98%)** | **25,131 / 25,137 (99.98%)** |
| Of that total, modeled | 18,532 | 18,949 |
| Of that total, measured | 6,888 | 6,182 |
| Intentional empty answers | 4 | 1 |
| Missing | 0 | 5 |
| Frequently used names with modeled or measured answers | 2,006 / 2,006 | 2,038 / 2,038 |

Each family contributes one unit per name it uses in a category. A name used by ten families counts ten times, even if one addon calls it thousands of times. The last row counts distinct names used by at least three families, without weighting.

The headline includes global and `C_*` APIs, widget methods, hooks, frames, tables, templates, enums, values and strings. **Calls alone** account for 16,063 of 16,067 weighted uses on Era (99.98%) and 16,392 of 16,393 on Forever (99.99%). Scripts, XML features, Lua features and events stay outside the headline.

This number counts names that have an answer. It does not count behaviors. A covered name can still differ from the game in an order, a limit or an error. The [widget contracts](contracts/ui.md) say which behaviors are measured, come from source or are chosen. Report a difference as a bug.

## What triggers an event

| Simulator listener check | Classic Era | Forever |
| --- | ---: | ---: |
| Event names received out of names used by addons | 573 / 593 | 621 / 632 |
| Share weighted by addon families | **98.29%** | **98.98%** |
| Names received only through incoming fixtures | 64 | 68 |
| Weighted share without those fixtures | 88.55% | 91.14% |

A listener must receive the event during a simulator scenario. An incoming fixture can supply a message from another player, for example. Firing an event yourself tests the handler. It cannot establish that a client will send that event, in that order, with those arguments. An event missing from this run may need another scenario or may be unavailable on that build.

## How strong is the evidence?

| Source | What you can conclude |
| --- | --- |
| Measured answer | The client supplied a value for a specific build and input. Check the recorded arguments before generalizing. |
| Model or loaded Blizzard Lua | Code supplies an answer or changes state. Test the branch and its observable effect. |
| Inferred behavior | The model lets you exercise a plausible outcome. Confidence stays **PARTIAL** when the test depends on that assumption. |
| Mock or supplied fixture | You control the input. A passing assertion shows how your addon handles it. Author mocks add no coverage credit. |
| Typed default, empty answer or stub | The call may complete without useful behavior. These answers do not count toward the headline. |

The percentages describe breadth. They cannot predict how many addons work, prove every argument combination, or verify native timing, rendering, protected actions or server decisions.

The [support review](support-rubric.md) tracked 51 specific API, widget and event questions left after the inventory review. Each case covers one behavior on one client. All 46 in scope have conditional tests, including 42 API or widget models and four simulated subscription failures. Five operations are excluded. Native behavior remains open for those 46 cases. These counts do not add to either table above.

## Check your addon

Run `ct test MyAddon --confidence` and inspect each client separately. If the report says **PARTIAL**, find the inferred response, mock, fallback or unchecked payload. If it says **HIGH**, verify that the expected path ran and that a wrong result fails the test. For example, after a bag change, assert the item count your addon displays.

If confidence is **PARTIAL**, choose the next check based on what you need to prove.

- To test your addon’s reaction, supply a [state fixture](addon-tests.md#the-ctx-reference) or mock a response. Try both success and failure.
- To verify the client’s answer, compare the same input on the same build with a [recording](offline-and-recordings.md#record-what-your-addon-needs). Use a [guided in-game check](verification.md#hand-off-a-visual-check) for visual or protected behavior.
- If the assumption does not affect the assertion, state that limit when reporting the result.

[Write addon tests](addon-tests.md) · [Verify a scenario](verification.md) · [Look up client contracts](contracts.md) · [Review evidence grades](support-rubric.md#grade-the-evidence)

## Reproduce this snapshot

Follow the [source and coverage setup](maintaining.md#rank-the-game-api-by-addon-use-and-measure-coverage-level-9). Run `make ui-source` with the pinned sources. Check `build/coverage-ui/era.json` and `build/coverage-ui/forever.json` against [the usage scan](../tools/clients/usage.json). Compare `headline`, `calls`, `target` and `eventDelivery` separately. Refresh both tables together when the builds, usage scan or models change.
