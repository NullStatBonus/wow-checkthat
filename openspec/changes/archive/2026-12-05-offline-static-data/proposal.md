## Why

Some game data is the same for every player and too large for per-developer recording: HereBeDragons walks the whole map tree at load (TomTom, Questie, RareScanner), and spell names and icons are read by 27 surveyed addon families (#373). Level 8 answers from a small built-in map tree and no spells.

## What Changes

- CTProbe v13: `/ctp harvest maps` (the tree from Cosmic and Azeroth, with names, types, parents, instances and world rectangles) and `/ctp harvest spells <first> <last>` (names and icons, 500 ids a frame), `/ctp harvest status`.
- `ct recordings` writes `<client>-maps.json` and `<client>-spells.json` from the harvest, also from a file with no recorded calls.
- Level 8 reads them (bundled `tools/recordings`, then `offline.recordings`): the harvested tree replaces the built-in one; `C_Spell.GetSpellName`, `GetSpellTexture`, `GetSpellInfo`, `DoesSpellExist` and Era's `GetSpellInfo` and `GetSpellTexture` answer harvested spells.

## Capabilities

### Modified Capabilities

- `offline-entry-runner`: level 8 reads harvested game data.

## Impact

`tools/ctprobe/CTProbe/CTProbe.lua`, `tools/ct.py`, `tests/harness.lua`, `tests/fake_defaults.lua`, docs. Additive. The harvest needs an in-game session per client (a manual step in the PR); until it runs, level 8 behaves as before. No CheckThat/ change.

## Non-Goals

- Atlas info: `C_Texture.GetAtlasInfo` keeps its 16 by 16 default; the client has no list of atlas names to walk (#377 tracks the remaining data gaps).
