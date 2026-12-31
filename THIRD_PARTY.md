# Third-party notices

CheckThat's code is MIT licensed (see `LICENSE`).

## Ace3 libraries

`CheckThat/Libs/` holds an unmodified subset of Ace3 (https://github.com/WoWUIDev/Ace3, commit `ac3d1225037e0dc74e025a72342c0f7824aae147`), licensed under the **BSD 3-Clause License** (`CheckThat/Libs/LICENSE-Ace3.txt`):

- `LibStub` (minor 2)
- `CallbackHandler-1.0` (minor 8)
- `AceAddon-3.0` (minor 13)
- `AceEvent-3.0` (minor 4)
- `AceDB-3.0` (minor 40)
- `AceConsole-3.0` (minor 7)
- `AceConfigRegistry-3.0` (minor 22)

See `CheckThat/Libs/VERSIONS.txt` for retrieval details.

## LibThatThat

`CheckThat/Libs/LibThatThat-1.0/` holds LibThatThat 1.0.21 (minor 21), MIT license
(`LICENSE` beside it), from https://github.com/NullStatBonus/wow-libthatthat at
commit `2868f3500c24a45bf3325809611cee1a9c581f17`. The upstream embed tool
generated `Versions.lua` for the installed library set. The library inventory
checker in `tools/ltt_inventory.py` comes from commit
`617f688f80f56a14695883863dc699a361852948` (1.0.16), under the same license.

## LibDeflate

`CheckThat/Libs/LibDeflate/` is a **modified** copy of LibDeflate 1.0.2-release (minor 3) by Haoqian He (https://github.com/SafeteeWoW/LibDeflate), zlib license (`LICENSE.txt` beside it). It compresses and expands the import and export strings.

**Local modification (marked `CheckThat patch` in `LibDeflate.lua`):** `DecompressDeflate(str, max_out)` stops and returns `nil, -20` once flushed output exceeds `max_out` (in `CreateDecompressState`, `DecodeUntilEndOfBlock`, `DecompressDeflateInternal`, and `DecompressDeflate`) to guard against decompression bombs from pasted import strings.

## Other

World of Warcraft is the property of Blizzard Entertainment. Test plans in `plans/` are converted from the in-game test plans of DontDoThat and ClosestVendor, by the same author. The KeepThat test fixture is a short copy of the KeepThat sample plan.
