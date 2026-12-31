# CheckThat — Share how the game answers

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

CheckThat tests addons in a copy of the game that needs no game. That copy must answer as the real one does. CTJournal is a small addon that notes how the real game answers while you play. Every character helps, and high-level Classic Era characters help most.

## What you do

1. From a repository checkout, build `build/CTJournal.zip` with `.venv/bin/python tools/journal.py pack` (or copy `tools/ctprobe/CTJournal/` directly) and copy the `CTJournal` folder into `Interface/AddOns` of your game. *(If a maintainer shared a prebuilt `CTJournal.zip` archive with you, unpack that instead.)*
2. Start the game and log in. CTJournal starts by itself. It has nothing to set up.
3. Play as you like, for as long as you like. `/ctj` shows what is still wanted from this character.
4. Log out to the character screen. Only then does the game write the file.
5. Send the file `CTJournal.lua`. It is in `WTF/Account/<your account>/SavedVariables`. Put it in a zip file and attach that to a GitHub issue. Send only this file, not the folder: the folder name can show your account.

Would you like a guided tour? Install CheckThat too, open the text file in `tours` (inside the packed `CTJournal.zip` archive) for your character, type `/ct`, press **Import a plan** and paste the text. Use `new` for level 1 to 5, `low` for level 6 to 39, `high` for level 40 and up, and `together` when you play with others. You can skip every step.

## What the file holds

It holds:

- the names of game functions and events with their answers, such as items, spells, quests, reputation, map position and where you are
- events around you, such as a spell of another player, without names
- calls that your other addons make to the same functions
- your class, race, level and game language, and a random number for each character

On Classic Era the journal only listens. It holds events and actions there, and no answers of game functions.

It does not hold names of players, realms or guilds, chat, your account name, your key bindings or graphics settings, the date, or how much money you have. When it leaves something out, it writes only the kind of value, such as "text". CTJournal never buys, sells, sends or deletes anything.

An issue on GitHub is public. Open the file in a text editor first if you want to check it.

When we add a file, a second check keeps only what the game itself wrote. Answers that differ from those of other characters stay side by side.

## What is wanted most

**Open questions** counts the functions, events and windows that CTJournal can note and that nobody has noted on the current version. *new*, *low* and *high* are the character groups above. One character is enough for each.

<!-- wanted: written by tools/journal.py -->

### Classic Era

| What to do | Open questions | Wanted from |
| :--- | :--- | :--- |
| Join and leave a group (with other players) | 34 | low, high |
| Cast, fail and cancel | 33 | low, high |
| Say something (with other players) | 31 | low, high |
| Spend a talent point | 14 | low, high |
| Change gear and gain experience | 13 | low, high |
| Open the guild window (with other players) | 13 | low, high |
| Do one quick quest | 13 | low, high |
| Open a profession | 12 | low, high |
| Fight a dungeon boss (with other players) | 11 | high |
| Target and inspect | 11 | low, high |
| Move an item in your bags | 10 | low, high |
| Duel, or play a battleground (with other players) | 10 | high |
| Win a fight | 10 | low, high |
| Call or dismiss your pet | 9 | low, high |
| Mount and dismount | 7 | high |
| Search in the group finder (with other players) | 6 | low, high |
| Look at the friends window (with other players) | 6 | low, high |
| Talk to someone with choices | 6 | low, high |
| Gain and lose an effect | 4 | low, high |
| Use your bank | 4 | low, high |
| Let the journal read | 4 | low, high |
| Walk into a city or an inn | 4 | low, high |
| Fly once | 3 | low, high |
| Trade with a player (with other players) | 3 | low, high |
| Search the auction house | 2 | low, high |
| Loot a monster | 2 | low, high |
| Send and take mail | 2 | low, high |
| Press the modifier keys | 1 | low, high |
| Learn one skill | 1 | low, high |
| Die once, if you do not mind | 0 | low, high |
| Repair damaged gear | 0 | low, high |
| Buy, sell and buy back | 0 | low, high |

### WoW Forever

| What to do | Open questions | Wanted from |
| :--- | :--- | :--- |
| Join and leave a group (with other players) | 53 | low |
| Say something (with other players) | 47 | low |
| Cast, fail and cancel | 47 | low |
| Win a fight | 42 | low |
| Do one quick quest | 31 | low |
| Look at the friends window (with other players) | 29 | low |
| Open the guild window (with other players) | 24 | low |
| Fight a dungeon boss (with other players) | 21 | high |
| Send and take mail | 21 | low |
| Change gear and gain experience | 20 | low, high |
| Search in the group finder (with other players) | 19 | low |
| Duel, or play a battleground (with other players) | 16 | high |
| Spend a talent point | 15 | low |
| Walk into a city or an inn | 13 | new, low |
| Call or dismiss your pet | 8 | low |
| Trade with a player (with other players) | 7 | low |
| Use your bank | 4 | low |
| Open a profession | 2 | low |
| Press the modifier keys | 2 | low |
| Loot a monster | 1 | low |
| Fly once | 1 | low |
| Search the auction house | 0 | low |
| Die once, if you do not mind | 0 | new, low |
| Repair damaged gear | 0 | new, low |
| Learn one skill | 0 | low |
<!-- /wanted -->

## For maintainers

`.venv/bin/python tools/journal.py pack` builds `build/CTJournal.zip` with the addon, the tours and this page. To add a file that somebody sent, see [The lasting probe](maintaining.md#the-lasting-probe). `journal.py page` updates the tables above.
