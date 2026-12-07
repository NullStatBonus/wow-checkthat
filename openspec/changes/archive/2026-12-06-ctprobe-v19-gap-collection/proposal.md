## Why

The 1.3.0 in-game collections answered only the question of each day: #401, #414, #416, #418 and #419 were filed before CTProbe v18 was finalized and none were folded in. The tester's time is the scarce resource. Issue #424 asks for one complete collection per client, gated on a gap manifest that the tests enforce, so no fact the fake client still guesses is left out of the next session.

## What Changes

- **Gap manifest** `tools/ctprobe/gaps.json`: every gap (id, category A idle / B setup / C fresh character / D import only / X not measurable with a reason, clients, source, session step). `tools/test_ctprobe_gaps.py` fails when a `docs/contracts.md` row or a `tests/fake_*.lua` / `tests/harness.lua` comment says chosen, guessed or unmeasured and names no gap; when an A, B or C gap has no probe stage, companion or plan; and when the probe writes a key the importer does not read.
- **Category D imported** with no game time: the fake client and `docs/contracts.md` answer with data already collected.
- **CTProbe v19**: gap readers (`Gaps.lua` and four area files) that write `CTProbeDB.gaps[build][CLASS-Race-level][id]`; idle readers run in the new `gaps` stage of `/ctp collect`; scene readers record while the player does the session steps; `/ctp gaps` prints the readiness report (collected, waiting for step N, the self-test plan's gaps). `/ctp collect` skips the harvests already saved (`/ctp collect full` runs them). On Forever the values and shapes stages read every name in parts; after a crash `/ctp collect crashed` splits the part that ran, and a part of one name is skipped and reported (V1, V2).
- **Companions**: `CTProbeGameType` (more TOC directives), `CTProbeLoD`, `CTProbeDepA` and `CTProbeDepB`, `CTProbeQuirks`, and `!CTEarly` (the error handler at file scope).
- **`ct.py gaps`**: checks the saved readings again, merges them into `tools/clients/measured-gaps.json`, and prints the same readiness lines.
- **Session scripts**: one per client, with numbered player actions, each with an estimated time.

## Capabilities

### New Capabilities

- `client-probe`: the gap manifest, the probe's gap readers, the readiness report and the importer.

## Impact

`tools/ctprobe/` (CTProbe v19 and companions), `tools/ct.py`, `tools/test_ctprobe_gaps.py`, `tests/test_ctprobe*.lua`, `tests/ctprobe_helpers.lua`, `tests/fake_*.lua` and `docs/contracts.md` (gap ids, D imports), `docs/harvesting.md`, `tools/ctprobe/README.md`. No addon code (`CheckThat/`) changes: census rev 5 is not needed, because the probe reads the frame parents and keys of W13. No version bump.
