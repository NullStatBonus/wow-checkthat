# Server rules

How a game server answers a player, in plain words. Offline level 11 (#1130) builds its server replies from these sheets.

One sheet for each flow: [vendor](vendor.md), [bank](bank.md), [trainer](trainer.md), [gossip](gossip.md), [mail](mail.md), [quest](quest.md), [loot](loot.md), [spells](spells.md), [combat](combat.md), [auction](auction.md), [group](group.md), [trade](trade.md), [guild](guild.md), [chat](chat.md) and [finder](finder.md).

## What a rule is worth

1. A recording of the real game (`docs/contracts.md`) always wins.
2. Blizzard's own UI code and the wiki say what the client shows. The sheets call this "documented".
3. An emulator rule is a starting guess. The Era sources follow game version 1.12, not 1.15. The WoW Forever source mixes old numbers, live data and its own work.
4. "Assumed" means that no source says it.

Where the sources disagree, the sheet names both. The code picks one and says which.

## Licence rules

The emulators are GPL programs and CheckThat is MIT. These rules keep them apart.

- A sheet describes behavior in our own words. It holds no code, comments, data tables or quest text from a source.
- An emulator's logic can guide our rules, failures and state changes. Write CheckThat's code new from that logic. Never copy or translate its code.
- An emulator does not show in which order the game client tells an addon of a change. Take that order from a recording of the client only.
- Tests use small invented vendors, quests and items.
- Never connect a game client to an emulator. Never record network traffic.

## Changing a sheet

Add the source with repository, commit, file and lines. When a recording settles an open question, move the answer into the rule, mark it "game" and remove the question. `tools/test_server_rules.py` checks the form.
