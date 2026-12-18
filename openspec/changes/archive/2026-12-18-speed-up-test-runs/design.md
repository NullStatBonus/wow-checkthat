# Design

## Context

Run 50335178255 spent 27m20s testing in one checkout. Most Lua files exercise both clients. The seed comparison also checks both clients in a single report. A client partition would repeat common work or need new cross-job joins.

## Goals / Non-Goals

Reduce CI wait and local verification time. Preserve all scenarios, coverage, pinned source tests, packaging, per-file Lua isolation and serial reproduction. Leave publishing permissions and workflows alone. Track release-specific changes separately from CI (#1003).

## Decisions

- Partition complete Lua files after expanding the character manifest. Distribute large files first. Partition Python by independent unit before local timing estimates. Job selection must agree across fresh and warm checkouts.
- Use fresh workspaces. Build fixture inputs in each Python job using the three Lua producers. Check for missing and empty files. The required test job checks dependency results even after cancellation or failure.
- Reuse verified immutable inputs within one run. Give each addon file and mutant its own Lua process and fresh client. Keep JSON as the fallback when serialization is unavailable.
- Measure a fixed test set before and after. Use the existing suite for the final verification. Report hosted timings separately.

## Risks / Trade-offs

More hosted jobs repeat setup and may queue. Keep matrix sizes small and use job timing to reassess. Keep historical weights out of cross-machine selection. Run fixtures from temporary directories and avoid sharing mutable state or downloaded cache entries.

## Local comparison

Against 36e86780, the same 119 verification and six seeded tests took 164.9s with two indivisible classes and 80.6s with eight workers. Both passed all 125. One case accounted for 110.4s before the change. It still runs all 36 defects on both clients with one and two inner workers, now in independent temporary trees at the same time. A separate 12-file HelloCT batch at two workers took 7.93s directly and 7.39s with prepared surfaces. All 48 results and every report field matched. The preparation cost favors keeping small runs direct. Hosted timings belong on the PR for #499 and #1003.
