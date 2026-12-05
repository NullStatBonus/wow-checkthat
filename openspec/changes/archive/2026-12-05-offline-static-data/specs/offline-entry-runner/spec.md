## ADDED Requirements

### Requirement: Level 8 answers maps and spells from harvested data
At level 8 the fake client SHALL read `<client>-maps.json` and `<client>-spells.json` from `tools/recordings`, then from the block's `recordings` folder. Harvested maps SHALL replace the built-in map tree for the `C_Map` answers. Harvested spells SHALL answer the spell name, icon and info calls for their ids, and nothing for another id. `ct recordings` SHALL write the files from CTProbe's `/ctp harvest` data, keeping only names, types, parents, instances, world rectangles and icons.

#### Scenario: Harvested data in the addon's folder
- **WHEN** a level 8 block names a recordings folder with a maps file that holds Dun Morogh and a spells file that holds Fireball
- **THEN** `C_Map.GetMapInfo(1426).name` is "Dun Morogh", the built-in Stormwind City is gone, and `C_Spell.GetSpellName(133)` is "Fireball"

#### Scenario: No harvested data
- **WHEN** no harvested file is there
- **THEN** the built-in tree answers and `C_Spell.GetSpellName(133)` answers nothing
