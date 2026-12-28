# Casting a spell

The player uses an action button, a spellbook entry, or `/cast`. The server checks the request, runs a cast time if the spell has one, and then applies it.

## Request
- Calls: a secure button or `/cast` macro on both clients. `CastSpellByName`, `CastSpell`/`CastSpellByID` and `UseAction` are protected, so addon code cannot call them. [W1]
- Arguments: the spell (name or id), and optionally a unit. The request carries the spell and its target.
- `SpellStopCasting` (or Escape) asks to cancel the cast. A channel is cancelled by moving, Escape, or cancelling its buff.
- Client checks before sending (documented): no `UNIT_SPELLCAST_SENT` fires for a spell on cooldown, or for a cast-time spell while another cast runs. So the client refuses these by itself. It does send when the target is out of range or out of sight. [W2]
- The client has a queue window (CVar `SpellQueueWindow`): a press near the end of a cast is held and sent later. Exact behavior on 1.15 and 1.60: assumed. [W3]

## Checks

### A. Era (order from vmangos; cmangos differences noted)
1. Spell unknown to the player, or passive: the request is dropped. No answer. Era [V1][C1]
2. `bad-target-self`: a harmful spell that needs a selected unit is aimed at yourself. "Invalid target". Era [V1]. cmangos has no such early check.
3. If the target is too low for this buff rank, the server casts a lower rank instead of failing. Era [V1][C1]
4. `cast-in-progress`: a cast-time spell is still being cast. SPELL_FAILED_SPELL_IN_PROGRESS, "Another action is in progress". A running channel or a spell still flying does not count; the new cast ends the channel. vmangos [V2]. **Disagreement:** cmangos does not refuse here; the new cast replaces the old one. [C2]
5. `spell-disabled`: the server operator switched the spell off. Era [V2]
6. `not-standing`: sitting, and the spell needs standing. SPELL_FAILED_NOT_STANDING. Era [V3]
7. `not-ready`: the spell or its shared category is on cooldown, or its school is locked by an interrupt. SPELL_FAILED_NOT_READY, or SPELL_FAILED_ITEM_NOT_READY for an item use. Era [V3][V7]
8. `caster-dead`: SPELL_FAILED_CASTER_DEAD, unless the spell may be used while dead. Era [V3]
9. `not-ready` (global cooldown): a global cooldown of the same group is running. Checked only at cast start. Era [V3]
   - cmangos order for 6 to 9: cooldown, global cooldown, dead, standing. [C3]
10. `in-combat`: the spell is only usable out of combat. SPELL_FAILED_AFFECTING_COMBAT. Start only in vmangos. Era [V3][C3]
11. `wrong-stance`: stance or shapeshift form does not fit. SPELL_FAILED_ONLY_SHAPESHIFT or SPELL_FAILED_NOT_SHAPESHIFT. Start only. Era [V3][C3]
12. `not-stealthed`: SPELL_FAILED_ONLY_STEALTHED. Start only. Era [V3][C3]
13. Water, indoor and outdoor limits: only-above-water, only-underwater, only-outdoors, only-indoors. Era [V3]
14. `caster-state`: the spell needs a state of the caster (for example after a dodge or block). SPELL_FAILED_CASTER_AURASTATE. Era [V3]
15. `moving`: auto shot and spells that break when you stand up are refused while moving. SPELL_FAILED_MOVING. An ordinary cast-time spell is **not** refused here; it is cancelled by the movement rule during the cast. Era [V3][C3]
16. Target checks, if there is a unit target: a stronger buff is already on it (`stronger-buff`, SPELL_FAILED_AURA_BOUNCED); target must be dead (`target-not-dead`); level too low or high; flying target; `line-of-sight` (SPELL_FAILED_LINE_OF_SIGHT); target in combat for "peaceful only" spells; `tapped` (another player owns the creature); dead/alive wrong, creature type wrong or friend/enemy wrong (`bad-target`, "Invalid target"). Era [V4]
    - vmangos adds facing rules for a few spells: must be behind, or in front of the target.
17. Mounted: on a flight path the cast fails (`on-taxi`). On a mount, vmangos dismounts the player and goes on; cmangos refuses the cast, unless the spell may be used while mounted. **Disagreement.** [V5][C4]
18. Items: the used item still exists and has charges; potion at full health or full power (`already-full-health`, `already-full-power`; the 1.15 and 1.60 clients have no text of that name, so the offline server does not model them); the right weapon (SPELL_FAILED_EQUIPPED_ITEM_CLASS), a usable item target, a spell focus object, reagents, tools. Era [V6][C4]
19. Range. `out-of-range` (SPELL_FAILED_OUT_OF_RANGE), `too-close` (SPELL_FAILED_TOO_CLOSE), `not-facing` (SPELL_FAILED_UNIT_NOT_INFRONT). Melee spells need melee reach and facing. Era [V6][C5]
20. Power. `no-power`: the clients have no SPELL_FAILED_NO_POWER text. They have ERR_OUT_OF_MANA, ERR_OUT_OF_RAGE and ERR_OUT_OF_ENERGY, shown as "Not enough mana" (rage, energy). A health cost must leave at least 1 health (this one fails as caster-state). Combo-point finishers need points on that target (`no-combo-points`). Item uses cost nothing. Era [V6][C5]
21. Control effects: stunned, confused, fleeing, charmed, silenced, pacified, each with its own SPELL_FAILED_ text. Some spells that remove the effect may be used. Era [V8]
22. Dead-corpse, taming, pet-needed and dispel rules of special spells. `nothing-to-dispel` when there is nothing to remove. vmangos [V5]
23. Aiming at a trade window item works only during a trade. vmangos [V5]

### B. Forever (modern order, ForeverCore; TrinityCore is the same in structure)
1. Request queue: if the global cooldown or the current cast has more than 400 ms left, the answer is `cast-in-progress` at once. ForeverCore adds the player's latency to the window (at most 250 ms more). TrinityCore does not. A newer queued press replaces the older one; the older one fails with no message. [F1][T1]
2. A queued press runs when the cast and the global cooldown are over (a running channel does not hold it back). Then: known and not passive, lower rank choice. ForeverCore lowers the rank only on friendly targets, TrinityCore on any unit target. [F1][T1]
3. `spell-disabled`, then `cast-in-progress` (a channel does not count). [F3][T2]
4. Check order: dead; an effect that allows only some abilities; cooldown; global cooldown; indoor/outdoor; form and stealth; caster state; in combat; target checks and facing; line of sight; pet; mount and flight; spell focus; items; range; power; control effects. [F2]
5. Moving: a cast-time spell that movement breaks is refused at the start when the player is moving (`moving`). This differs from Era rule A15. [F3][T2]
6. In range checks, too near also reports out-of-range, not too-close. [F4]

## Success
Order (Era) [V2][V9][V10]:
1. **Start.** Buffs that end on any action drop. The cast timer starts. The global cooldown starts now. No power, item or cooldown is used yet.
2. **Instant spells** finish in the same step.
3. **End of cast time.** Checks run again: target still exists; then power; then the whole list again, without the global cooldown, stance and stealth checks, and with more range allowance. vmangos also skips the combat check; cmangos repeats it. A failure here interrupts the cast and takes nothing.
4. The spell cooldown starts.
5. Power is taken, then reagents and ammunition. All or nothing: a failed cast takes none of them.
6. The success answer is sent, then the effect. A spell with a missile applies its effect when the missile arrives. A miss or resist is still a successful cast (power and cooldown are used).
7. Spells whose data says so (mostly cast-time spells) restart the melee swing timer.

Channels: power and cooldown are taken when the channel starts. The effect then ticks. A broken channel gives nothing back.

## Client view
Event names are documented [W2]. The order is **assumed** unless marked. "Game" orders are in `tests/fake_orders.lua`. Era has one, of an instant cast. The orders of a cast with a cast time are from Forever.
- Instant success: `UNIT_SPELLCAST_SENT` → `UNIT_SPELLCAST_SUCCEEDED` → power → cooldown events (`ACTIONBAR_UPDATE_COOLDOWN`, `SPELL_UPDATE_COOLDOWN`). Combat log: order assumed. Era (game): one frame has `SENT`, power, `SUCCEEDED`, power again and the cooldown events. Forever (game): `SENT` and `SUCCEEDED` share a frame in every complete recording. The recordings do not say which key press they answer, so the time from the press to `SENT` is not known.
- Cast-time success: `SENT` → `START` → (time) → `SUCCEEDED` → `STOP`. Forever (game): `SENT` and `START` share a frame, and so do `SUCCEEDED` and `STOP`.
- Channel: `SENT` → `CHANNEL_START` → `SUCCEEDED` → `CHANNEL_UPDATE` (pushback) → `CHANNEL_STOP`. Assumed.
- Refused at start: `SENT` → `UNIT_SPELLCAST_FAILED` and `UI_ERROR_MESSAGE(type, text)`. No `START`. Assumed order.
- Refused by the client itself (cooldown, busy): Forever (game): `FAILED`, `CURRENT_SPELL_CAST_CHANGED`, `UI_ERROR_MESSAGE` in the frame of the call, no `SENT`. A melee ability on a target too far away gave the same.
- Interrupted during the cast: Forever (earlier build 70235): `INTERRUPTED`, `STOP`, then `INTERRUPTED` two times in the same millisecond, or three times 200 ms later.
- Failed at the end check: `FAILED` or `INTERRUPTED`, then `STOP`. Assumed.
- Pushback: `UNIT_SPELLCAST_DELAYED`; `UnitCastingInfo` then shows a later end time.
- The number in `UI_ERROR_MESSAGE` changes between patches. Match the text. (documented) [W4]

## Limits and timing
**Cast time:** from the spell, changed by talents, buffs and casting speed. 0 means instant.

**Global cooldown:**
- Normally 1.5 s; some abilities 1.0 s (data). Only spells that have one.
- Era: for magic spells with the 1.5 s value, casting speed shortens it, floor 1.0 s. Melee, ranged and "ability" spells are not shortened. 1.12 rule, not confirmed for 1.15. [V7][C6]
- Forever: ForeverCore says haste does not shorten it. TrinityCore (retail) does, floor 0.75 s. [F5][T3]
- A cast cancelled during its cast time gives the global cooldown back. [V2][F6]
- Servers shorten their own timer a little to hide lag: vmangos by one update step, cmangos by latency up to 300 ms plus one step. The client shows the full value. [V7][C6]

**Cooldown:**
- Starts at the **end** of the cast (Era). A few modern spells start it at cast start. [V9][T2]
- Spells in one category share a category cooldown. An item's own values replace the spell's.
- Some spells (stealth-like) hold the cooldown until the effect ends.
- Ranged-weapon shots add the weapon's attack time. [V7]
- Cooldowns are saved across logout. [V11]

**Range:** Era, vmangos: max range + 1.25 yards at start, + 6.25 yards at the end of a cast (players). cmangos: at the end, + 10% of range, at most 3 yards; an instant spell is not range-checked again. **Disagreement.** [V6][C5]

**Movement:** vmangos cancels when the position moves more than 0.5 yards on any axis; cmangos on any change; modern code looks at the moving state. Only spells whose data says movement breaks them. Next-swing, auto shot and instant spells are not cancelled. [V10][C7][F3]

**Damage:**
- Spell data says: nothing, cancel, or pushback.
- Era pushback: +1.0 s, then +0.8, +0.6, +0.4, then +0.2 s for each further hit. The remaining time never exceeds the full cast time. 1.12 rule, not confirmed for 1.15. [V12][C8]
- Forever: +0.5 s each hit (ForeverCore, TrinityCore). **Disagreement** with Era. [F7][T4]
- Channel pushback: Era removes the same amounts from the channel; Forever removes 25% of the duration per hit. [V12][F7]
- Talents can prevent pushback by chance or reduce it.

**Other interrupts:** stun, fear, confusion, feign death, death, target disappears, jumping during a channel, turning for a few channels, school interrupt (locks that school for a time), player cancel.

## Races
- Two presses: during a cast-time spell, vmangos refuses the second and cmangos replaces the first. During a channel, both let the second end it. Forever queues only in the last 400 ms.
- Target dies or leaves during the cast: the cast is cancelled; nothing is used. Era (vmangos, cmangos). For a death on Forever: not reviewed.
- Resources spent elsewhere during the cast: the end check fails; nothing more is used.
- Lost success reply: the server has already applied the spell. The client's state updates from the next unit and cooldown updates. Assumed.
- Logout or disconnect during a cast: the cast is lost. Cooldowns already started stay.

## Not settled
The probe only records events, their arguments, `GetTime()`, `UnitCastingInfo`, `GetSpellCooldown` (or `C_Spell`), and power before and after. Run each on both clients.
1. Order of events for one instant, one cast-time and one channelled spell that the player casts.
2. Player presses a spell while out of range; while facing away; without enough power; while sitting; on cooldown; during a cast. Record every event and UI error, and whether `SENT` fired.
3. Player cancels a cast by moving, and by Escape. Record order, and the global cooldown before and after.
4. Player starts a cast-time spell while already walking: refused at once, or started then stopped?
5. A creature hits the player during casts, several times: record `UnitCastingInfo` end time after each hit.
6. Press a second spell at several times before a cast ends: record which presses run.
7. The global cooldown value with a casting speed buff (start and duration from the cooldown call).

## Sources
Read 2026-12-25. Line numbers are approximate spans.
- [V1] vmangos/core c7a3a69, src/game/Handlers/SpellHandler.cpp 250-305. Era.
- [V2] same, src/game/Spells/Spell.cpp 3348-3600. Era.
- [V3] Spell.cpp 5295-5434. [V4] 5436-5650. [V5] 5651-5800, 6200-6484. [V6] 6873-7480. [V8] 6564-6700. Era.
- [V7] src/game/Objects/SpellCaster.cpp 2396-2557; Player.cpp 22181-22430. Era.
- [V9] Spell.cpp 3592-3930, 5044-5074. [V10] Spell.cpp 3980-4250. [V11] Player.cpp 3900-3955. Era.
- [V12] Spell.cpp 7480-7560, Spell.h 426; Unit.cpp 915-955. Era.
- [C1] cmangos/mangos-classic 461f863, src/game/Spells/SpellHandler.cpp 311-388. Era.
- [C2] Entities/Unit.cpp 4221-4240. [C3] Spells/Spell.cpp 2998-3040, 4752-4880. [C4] 5165-5202. [C5] 5204-5225, 6297-6482. [C6] Entities/Player.cpp 20583-20630. [C7] Spell.cpp 3585-3600. [C8] Spell.cpp 6885-6950, Spell.h 829. Era.
- [F1] Karrz1/ForeverCore 54d0dfb, src/server/game/Entities/Player/Player.cpp 34680-34960; Handlers/SpellHandler.cpp 229-260. Forever.
- [F2] same, Spells/Spell.cpp 6077-6600. [F3] 3532-3660, 4375-4390, 7649-7670. [F4] 7751-7800. [F5] 9791-9880. [F6] 3713-3780. [F7] 8529-8600. Forever.
- [T1] TrinityCore 9ad22a3, src/server/game/Entities/Player/Player.cpp 31581-31860; Handlers/SpellHandler.cpp 234-251. Modern.
- [T2] Spells/Spell.cpp 3429-3607. [T3] 9206-9270. [T4] 8016-8100. Modern.
- [W1] warcraft.wiki.gg "API CastSpellByName". [W2] "UNIT_SPELLCAST_SENT" and related event pages. [W3] "CVar SpellQueueWindow". [W4] "UI_ERROR_MESSAGE".
