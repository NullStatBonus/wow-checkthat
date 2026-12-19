# Design

## Context

The plan verifier already identifies required assertion indices. The Git hook receives actual ref updates. GitHub tests the PR merge commit. Each is the authoritative input for its decision.

## Goals

Keep player-only diagnostics visible and preserve mandatory executable evidence. Avoid duplicate full runs only when a current, protected PR is required.

## Non-Goals

- None.

## Decisions

Use the shared assertion predicate in plan review. Keep all assertions in the compiled import and replay. Require any supplied scenario mapping to work, but credit only cards with required evidence. Preserve the independent foundation error check.

Use the existing aggregate status. Derive Windows scope from the merge diff with deletion and rename coverage. An absent decision or an unsuccessful required job blocks the aggregate. Keep the existing post-merge workflows. Release and tag validation remain independent.

Check actual Git refs, origin, current main revision and GitHub rules at push time. Keep the local policy gate. Require a matching stamp whenever the hook cannot prove eligibility. Avoid caching permission. Keep shell command inspection conservative because it cannot establish what Git will send.

## Risks and rollback

An outage increases local verification time. Restoring the full stamp rule is sufficient to disable the optimization. A diagnostic can never authorize a player verdict. Exercise missing, mixed, blocked and stale cases before merge.

## Runner decision for #499 and #1003

Keep three Lua and two Python partitions. Run independent clients concurrently inside them. Keep cross-client assertions together. A separate runner per client adds setup and would still require a shared job for those assertions. Keep both pinned UI checks, package verification, plan handoff, policy and mutation checks. Keep post-merge verification.

### Hosted runs

Successful GitHub Actions jobs include provisioning and all required work. Wall time runs from workflow creation to completion. Queue time below is the delay to the first job start. Runner minutes sum individual Linux job durations without rounding each job up. Windows elapsed time is separate and overlaps Linux. GitHub's timing endpoint reported zero billable milliseconds for all ten Linux runs and all eight applicable Windows runs. Runner occupancy remains a real scheduling cost.

| Linux run | Trigger | Wall | First start | Runner minutes | Windows wall |
| --- | --- | ---: | ---: | ---: | ---: |
| [Serial suites](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50330425070) | PR | 20m37s | 5s | 30.43 | [8m22s](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50330425049) |
| [Same tree](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50335178255) | main | 29m12s | 7s | 37.32 | 9m33s |
| [Language partitions](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50357589095) | PR | 8m01s | 6s | 36.22 | 4m17s |
| [Same tree](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50366403499) | main | 6m10s | 6s | 33.10 | 3m26s |
| [Concurrent clients](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50371164738) | PR | 6m35s | 6s | 35.88 | 4m40s |
| [Same tree](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50409568252) | main | 6m21s | 6s | 31.97 | 3m53s |
| [Scoped absences](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50441609488) | PR | 5m27s | 5s | 31.20 | 4m27s |
| [Same tree](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50442802740) | main | 5m55s | 6s | 33.48 | 6m26s |
| [Agent guidance](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50443511176) | PR | 6m08s | 5s | 33.55 | outside path filter |
| [Same tree](https://github.com/NullStatBonus/wow-checkthat/actions/runs/50444139624) | main | 5m50s | 5s | 32.43 | outside path filter |

These runs span revisions and runner loads. They establish a practical range. They cannot attribute a precise savings to one edit. The three recent PRs with concurrent clients took 5m27s to 6m35s. Local verification of the scoped absence change took 7m58s before its 5m27s PR run. Deferring that local stage can remove one serial wait on eligible branches. It never removes CI or authorizes a release.

[PR #1012](https://github.com/NullStatBonus/wow-checkthat/pull/1012) compared 477 Lua files, including duplicate basenames. The extra runner case accounted for the count difference. The same 125 verification and seeded cases took 164.9s with two class workers and 80.6s with method scheduling. Twelve copies of the two-client HelloCT test yielded 48 matching results with and without preparation. Linux Python ran 1,245 then 1,250 tests with five skips on each PR. Windows ran the same totals with 280 then 281 skips. The net change reflects two new platform-dependent tests and one restored tag test. Historical logs lack individual skip identities. Full Python jobs now print each skipped ID and reason. Workers must return the exact discovered test IDs. A skip is never evidence for the omitted behavior.

### Same-revision comparison

Local macOS measurements used the startup-test tree, with unchanged runners from [4a19c938](https://github.com/NullStatBonus/wow-checkthat/commit/4a19c938). Each trial ran 18 Python gate fact tests and the four HelloCT bag and reporting cases across Era and Forever. No UI source, client data or external dependencies changed across trials. Each lane received a separate checkout copy. Run `python -m unittest -v tools.test_gates.Facts` and `python tools/ct.py test examples/HelloCT --client both -j 2 --format json`. For client splitting substitute two commands, each with one client and `-j 1`. The baseline runs the combined client command before Python. Both alternatives overlap Python with client testing.

Medians of three rotating trials in seconds. Cold includes fresh file copies. Warm reuses the copy with fresh processes and reports. No OS cache flush. Worker cost sums lane durations including setup. The final pair was repeated after normalizing the temporary checkout prefix in the fault message. All successful outputs matched by client, case, prediction and verdict with zero skips. The failure trial changed the first bag count expectation from 1 to 99 and required the same failing assertion, source line and wrong value for both clients. First failure is time to the first completed failing client job, from one warm trial per layout.

| Layout | Cold | Warm | Cold setup sum | Warm worker sum | First failure |
| --- | ---: | ---: | ---: | ---: | ---: |
| Sequential groups | 7.170 | 5.264 | 2.002 | 5.264 | 2.305 |
| Language groups | 4.489 | 3.315 | 2.389 | 5.748 | 2.353 |
| Separate clients | 4.717 | 3.292 | 4.142 | 7.400 | 1.680 |

The separate client jobs reported this fault earlier but saved only 0.023s warm and used 29% more worker time than language groups. They were slower cold. This focused comparison does not estimate full hosted client sharding. Reconsider if client-specific work starts to dominate the critical path.
