## Why

The CTProbe v19 sessions (#424) left some gaps open (#425, #416). Some of them have no missing game data: the readings are in the tester's saved variables, and the importer dropped them. Three readers took a wrong reading because of a reader bug or a missing player action. Read only those three again, in one short session per client.

## What Changes

- **Importer:** `ct.py gaps` keeps `name` in S3 and U12, where it is game text (spec, talent tab, talent and skill line names). All other private field names are dropped as before. A re-import of the v19 saved variables adds the spec names of all nine Era classes, the Warrior and Hunter talent trees with names, and the Era skill line names to `tools/clients/measured-gaps.json`.
- **CTProbe v20:**
  - U6 reads a red creature as hostile, a yellow attackable one as neutralAttackable, and an attackable friendly unit (a duel) as attackableFriendly. At login it moves a v19 yellow "hostile" reading to neutralAttackable and keeps a reading already there.
  - I10 starts a pick-up only on an item lock or on a cursor that leaves the default. In v19 the default cursor used up the three readings.
  - I17 reads the Encounter Timeline half a second after Edit Mode opens (EventRegistry `EditMode.Enter`). It keeps the v19 closed reading, and only the Edit Mode reading counts as collected (`G.DONE`, `GAP_DONE`).
- **Session:** `plans/collect-v20.yaml` has a version check, a red target, a yellow target, one bag pick-up and, on Forever only, Edit Mode for two seconds.
- **Manifest:** I17 becomes a B gap at the new step 14. Steps 2 and 14 name the red and yellow creatures and Edit Mode.

## Capabilities

### Modified Capabilities

- `client-probe`: the importer keeps game-text names in the gaps listed for that.

## Impact

`tools/ct.py`, `tools/ctprobe/` (CTProbe v20, `gaps.json`, `GapList.lua`), `tools/clients/measured-gaps.json`, `plans/collect-v20.yaml`, `tests/replay/collect-v20.lua`, `tests/test_ctprobe*.lua`, `tests/test_replay.lua`, `tools/test_ctprobe_gaps.py`, `Makefile`, `docs/contracts.md`, `docs/maintaining.md` and `tools/ctprobe/README.md`. No addon code (`CheckThat/`) changes, so there is no version bump.
