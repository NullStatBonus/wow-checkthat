# Melee, damage, death, release, resurrection, experience, reputation

The player attacks a target, takes damage, may die, releases the spirit, comes back, and gets experience and standing for kills.

## Request
| Action | Call or click (both clients) | Client checks before sending |
|---|---|---|
| Start attack | right-click, `/startattack`, `AttackTarget()` (protected) | has a target (assumed) |
| Stop attack | `/stopattack`, clearing the target | none |
| Release | "Release Spirit" button, `RepopMe()` | player is dead (assumed) |
| Revive at corpse | `RetrieveCorpse()` from the popup | popup waits for `GetCorpseRecoveryDelay()` (Blizzard UI) |
| Accept or decline a resurrection | `AcceptResurrect()` / `DeclineResurrect()` | an offer is shown |
| Spirit healer | talk to the healer and confirm the loss | in talk range (assumed) |
| Self-resurrect | the popup button (soulstone, ankh) | the option exists |

## Checks

### Start attack
1. Charmed: ignored. Era [V1]
2. Target missing or not attackable: the server answers "attack stopped". UI "You cannot attack that target" (assumed text). Era [V1]
3. `cannot-attack`: you or the target are dead, you are mounted, or the creature is returning home (evading). No new attack starts. "Attack stopped" is sent only if you were not already attacking; an earlier attack goes on. vmangos [V1][V2]
4. A new target ends the old attack. Era [V2]

### Each swing (while attacking)
1. A cast or channel is running: no swing. Era [V3]
2. Swing timer not ready: nothing.
3. `cannot-attack`: stunned or similar, or pacified: swing waits. vmangos [V4]
4. `attack-dead`: either side is dead: vmangos stops the attack and sends the error. cmangos sends the error and keeps trying. **Disagreement.** [V3][V4][C1]
5. `not-in-range`: out of melee reach: swing waits. The error is sent once, not every try. [V3][V4]
6. `not-facing`: target outside the front 120°: swing waits; error sent once. vmangos skips this check when the two are almost on top of each other; cmangos has no such exception. [V3][V4][C1]
The waiting swing tries again after about 0.1 s or a little more. [V3]

### Release
1. Alive or already a ghost: ignored. Era [V5]
### Revive at corpse
1. Alive: ignored. 2. Not a ghost: ignored. 3. No corpse: ignored. 4. `too-soon`: the reclaim delay, counted from the release, has not passed. 5. `too-far`: more than 39 yards from the corpse. 6. Battleground not running: ignored (vmangos only). All are silent. Era [V5][C2]
### Resurrection offer
1. Offer created only if the target is dead and has no other pending offer (first offer wins). Era [V6]
2. Answer: ignored if alive; "no" clears the offer; "yes" is honoured only for the player who offered. [V5]
### Spirit healer
1. The healer must exist, be a spirit healer and be in talk range. Silent otherwise. [V7]

## Success

### Swing result (Era, one roll, in this order) [V8]
Evade (creature returning) → miss → sitting player victim: automatic crit → dodge → parry → glancing (player hitting a creature, white hits) → block → crit → crushing (creature attackers far above the victim) → normal hit.
- From behind: a player cannot dodge; nobody can parry or block.
- A higher-level creature is harder to hit: chances shift with the gap between weapon skill and defense. A creature below level 10 dodges, parries and blocks less.
- Off-hand swings are spaced at least 0.2 s from the main hand. [V3]
- 1.12 rule, not confirmed for 1.15. Forever: ForeverCore uses the modern combat table; not reviewed here.

### Damage
Health drops by the damage. Some buffs break. A cast is pushed back or cancelled (see spells.md). Both sides enter combat. A duel stops at 1 health. [V9]

### Death
In order [V10][V11]: auras that end on death are removed; health 0; you are dead; combo points, pet, shapeshift and any pending resurrection offer are cleared; an open loot window closes. If a creature killed you (not a player, not in a battleground), all equipped gear loses 10% durability. A self-resurrect option is noted if you have one.
- If you do not release within 6 minutes, the server releases you. Not in instances, where there is no release timer. vmangos, cmangos [V12][C2]

### Release [V13]
The pet is dismissed. You become a ghost with 1 health. A corpse stays where you died. You are moved to the nearest graveyard of your side.

### Revive
| Way | Health and mana | Other costs |
|---|---|---|
| At corpse | 50% (battleground 100%) | none |
| Player spell | amounts from the spell, capped at your maximum | none; you move to the caster's offer spot |
| Spirit healer | 50% | 25% durability on equipped **and** bag items; sickness |

Rage is 0. Energy is 50% at corpse or healer, full from a player spell. The corpse turns to bones. [V5][V14][V15]

**Resurrection sickness** (healer only): none below level 11; from 11, lasts (level − 10) minutes, up to 10 minutes from level 20. [V14][F1]

### Experience (kills)
Order [V16][V17]: kill credit goes to the player or group that tapped the creature → reputation → experience → quest kill count.
1. No experience if: you are dead, at level cap, the creature is grey to you, or it gives none (summoned critters, totems).
2. Base amount: your level × 5 + 45. Higher creature: +5% per level, at most +20%. Lower, not grey: multiply by (Z + creature level − your level) / Z. Z grows with your level: 5 below level 8, about 11 in the twenties, 17 at 60. [V18]
3. Grey level: none below level 6; level − 5 − floor(level/10) up to 39; level − 1 − floor(level/5) from 40. [V18]
4. Elite: ×2, or ×2.5 in a five-player dungeon. Creature pets ×0.75. [V18]
5. Rest: while the rest pool lasts, a kill gives a bonus equal to the amount again, and the pool shrinks by it. Quest experience gets no rest bonus. [V17]
6. Level ups repeat while the total passes the next level. Leftover is kept.
7. Group: only living members near the kill get experience (dead members nearby still get reputation). Shares are by level. A member above the highest member for whom the creature is not grey gets none. If that member is not the highest in the group, shares are about halved. Group total bonus: 3 players ×1.166, 4 ×1.3, 5 ×1.4; above 5 it falls. [V16][V18]

**Forever differences (ForeverCore, its own reading of hotfixes; low confidence):** dungeon kill experience is 60% of Era; in a five-player dungeon nobody in the party earns any once the top level in the party beats the level of the enemy by 13 or more. An optional unproven rule bases lower-creature experience on the creature's level (off by default). [F2]

### Reputation (kills and quests) [V19][V20]
1. Creature data names the factions, the amount and the highest rank that kills can reach. No gain above that rank.
2. Gain bonuses (auras) apply to positive amounts. Grey kills may give less (server setting).
3. Quest gains shrink when you are far above the quest: from 6 levels above, 80%, 60%, 40%, then 20%.
4. Some factions also give half to their parent group, or spill to related factions.
5. Standing stays between −42000 and +42999. At hostile or lower, "at war" is set. The faction becomes visible.
Rank sizes in points: hated 36000, hostile 3000, unfriendly 3000, neutral 3000, friendly 6000, honored 12000, revered 21000, exalted 1000.

## Client view
| Event chain | Source |
|---|---|
| Auto attack on: `PLAYER_ENTER_COMBAT`. Off: `PLAYER_LEAVE_COMBAT`. Not the same as being in combat. | documented [W1] |
| Combat start: `PLAYER_REGEN_DISABLED`, then `PLAYER_IN_COMBAT_CHANGED`, same frame. `InCombatLockdown()` still false; true a frame later. | game (contracts.md) |
| Combat end: `PLAYER_IN_COMBAT_CHANGED`, then `PLAYER_REGEN_ENABLED`, same frame. Lockdown already false. | game (contracts.md) |
| Damage: `UNIT_HEALTH`, `COMBAT_LOG_EVENT_UNFILTERED` (read with `CombatLogGetCurrentEventInfo`) | documented; order assumed |
| Swing errors: `UI_ERROR_MESSAGE` ("too far away", "facing the wrong way") | assumed |
| Death: `PLAYER_DEAD`. Era can send it a second time 0.6 to 0.8 s later. The second one changes nothing. | documented [W2]; game, earlier build (`tests/fake_orders.lua`) |
| Release: `PLAYER_ALIVE` (while now a ghost: `UnitIsGhost` true). Forever: then `PLAYER_FLAGS_CHANGED` twice, `UNIT_HEALTH`, same frame. | documented [W3]; game on Forever (`tests/fake_orders.lua`) |
| Back to life after release (corpse, spell, healer): `PLAYER_UNGHOST`. Forever, at the corpse: `PLAYER_FLAGS_CHANGED` before it, `UNIT_HEALTH` after it, same frame. | documented [W4]; game on Forever (`tests/fake_orders.lua`) |
| Accept a spell before release: `PLAYER_ALIVE`, no `PLAYER_UNGHOST` | documented [W3][W4] |
| Offer: `RESURRECT_REQUEST(name)` | documented [W5] |
| Near own corpse: `CORPSE_IN_RANGE` | documented (Blizzard UI) |
| Experience of a kill: `CHAT_MSG_COMBAT_XP_GAIN`, then `PLAYER_XP_UPDATE` in the same frame or up to 141 ms later. `UNIT_DIED` can come before or after the message. | game on Forever (`tests/fake_orders.lua`); assumed on Era |
| Level up: `CHAT_MSG_COMBAT_XP_GAIN`, `PLAYER_LEVEL_UP`, `PLAYER_LEVEL_CHANGED`, `UNIT_LEVEL`, `PLAYER_XP_UPDATE`. | game on Forever, earlier build 70862; assumed on Era |
| Reputation of a kill: `CHAT_MSG_COMBAT_FACTION_CHANGE`, `COMBAT_TEXT_UPDATE`, `FACTION_STANDING_CHANGED`, `UPDATE_FACTION`, before `PLAYER_XP_UPDATE`. | game on Forever, earlier build 70862; assumed on Era |

Silent failures (release, revive) give no event.

## Limits and timing
- Auto release: 6 minutes. [V12]
- Corpse reclaim delay: 30 s; 60 s on a second death within 5 minutes of the window; 120 s after that. Each death extends the window by 5 minutes, at most 15. [V21][C2][F3]
- Revive radius: 39 yards. [V22]
- Leaving combat: against creatures, when no creature has you on its threat list. After player combat, about 5.5 s more. A creature that goes out of sight in the open world drops you. [V23]
- Resurrection offer expiry: the server keeps it until answered or a new death; the popup has its own timer. Exact time: unknown.

## Races
- Two resurrection casts: the first offer stays.
- You release while a cast on you runs: casts on you are interrupted. [V13]
- Offer from a dungeon you are not bound to: you arrive at the entrance. [V15]
- Die and log out: you keep the death state; after a release, the reclaim delay is restored from the release time. Unknown for the live game.
- Two players hit one creature: the first to tap gets credit for both experience and reputation.

## Not settled
Each probe records events with arguments, `GetTime()`, health, power, `UnitIsGhost`, `UnitIsDeadOrGhost`, XP and faction values, before and after the player's own action.
1. Die to a creature: events in order; durability before and after.
2. Release, then revive at the corpse: events, `GetCorpseRecoveryDelay()`, health and mana after. Die twice within 5 minutes to check 30 then 60.
3. Use the spirit healer (player's choice): durability of equipped and bag items, sickness duration.
4. Accept a resurrection before and after release.
5. Kill one creature of known level: exact XP, order of XP, faction and level events. Compare on both clients, in and out of a dungeon.
6. Attack from too far and facing away: error text and how often.

## Sources
Read 2026-12-25. vmangos/core c7a3a69 (Era), cmangos/mangos-classic 461f863 (Era), Karrz1/ForeverCore 54d0dfb (Forever). Paths under src/game (Forever: src/server/game).
- [V1] Handlers/CombatHandler.cpp 32-62. [V2] Objects/Unit.cpp 4496-4647. [V3] Unit.cpp 405-496. [V4] Unit.cpp 385-403.
- [V5] Handlers/MiscHandler.cpp 48-68, 576-623. [V6] Spells/SpellEffects.cpp 5234-5254. [V7] Handlers/NPCHandler.cpp 402-450.
- [V8] Objects/SpellCaster.cpp 428-730. [V9] Unit.cpp 690-800, 900-955. [V10] Unit.cpp 981-1215. [V11] Objects/Player.cpp 1507-1545. [V12] Player.h 71, Player.cpp 1290-1301, 4676-4690.
- [V13] Player.cpp 4562-4613, 4969-5012. [V14] Player.cpp 4615-4672; World.cpp 768. [V15] Player.cpp 20142-20197.
- [V16] Group/Group.cpp 2307-2420. [V17] Player.cpp 2982-3030, 8206-8225. [V18] Formulas.h 32-200.
- [V19] Player.cpp 6237-6428. [V20] ReputationMgr.cpp 30, 211-275, ReputationMgr.h 70-72.
- [V21] Player.cpp 103-106, 20265-20330. [V22] Objects/Corpse.h 40. [V23] Unit.cpp 256-285, 5929-5950; UnitDefines.h 68; Player.cpp 1266-1270, 19018-19040.
- [C1] mangos-classic Entities/Unit.cpp 647-734. [C2] Entities/Player.cpp 128-131, 1350-1363, 1545-1556, 4560-4575, 19384-19413; Entities/MiscHandler.cpp 603-634; Entities/Corpse.h 36.
- [F1] ForeverCore Entities/Player/Player.cpp 4903-5000. [F2] Miscellaneous/Formulas.h 140-240; World/World.cpp 761-762, 1096. [F3] Player.cpp 170-178.
- [W1] warcraft.wiki.gg "PLAYER_ENTER_COMBAT". [W2] "PLAYER_DEAD". [W3] "PLAYER_ALIVE". [W4] "PLAYER_UNGHOST". [W5] "RESURRECT_REQUEST".
- Game recordings: docs/contracts.md, combat start and end rows.
