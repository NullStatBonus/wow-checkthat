## 1. Gap manifest

- [x] 1.1 `tools/ctprobe/gaps.json` from the #424 inventory; `tools/ctprobe/gen_gap_list.py` writes `GapList.lua`.
- [x] 1.2 `tools/test_ctprobe_gaps.py`: manifest shape, markers, the generated list, the dry-run keys.
- [x] 1.3 Gap ids on every marked line of `docs/contracts.md`, `tests/harness.lua` and `tests/fake_*.lua`; new gaps for lines no inventory gap covered.

## 2. Category D

- [x] 2.1 The fake client and `docs/contracts.md` answer with the data already collected; a test for each changed answer.

## 3. CTProbe v19

- [x] 3.1 `Gaps.lua`: readers, storage, privacy helpers, scenes, readiness report, crash-tolerant parts.
- [x] 3.2 `/ctp collect` v19 stages: skip saved harvests, `gaps`, Forever values and shapes in parts, `crashed`.
- [x] 3.3 Readers for every A, B and C gap (unit, items, UI, system), with scene simulations for the dry run.
- [x] 3.4 Companions: `CTProbeGameType`, `CTProbeLoD`, `CTProbeDepA`, `CTProbeDepB`, `CTProbeQuirks`, `!CTEarly`.
- [x] 3.5 `tests/test_ctprobe_gaps.lua` dry run on both clients at level 9 with the privacy and no-action checks; `tests/test_ctprobe.lua` for the v19 collect.

## 4. Tools and docs

- [x] 4.1 `ct.py gaps` with `--check`; tests in `tools/test_ctprobe_gaps.py`.
- [x] 4.2 `tools/ctprobe/README.md`, `docs/tools-guide.md`, `docs/maintaining.md` (`docs/harvesting.md` points to the maintaining guide and needs no change).
- [x] 4.3 The session scripts (a CheckThat plan per client) and the self-test plan checks for P1, P2, P4, P6, P8.

## After the sessions

- [x] Import the gaps, shapes and values of both clients (`ct gaps`, `ct shapes`, `ct values`)
- [x] Move each measured gap from chosen to measured in the fake client and `docs/contracts.md`
- [x] Comment on each linked issue with its result; open #425 for the gaps that stay chosen
- [x] Run `make test` once
