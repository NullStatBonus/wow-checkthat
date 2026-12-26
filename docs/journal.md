# CheckThat — Share how the game answers

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

CheckThat tests addons in a copy of the game that needs no game. That copy must answer as the real one does. CTJournal is a small addon that notes how the real game answers while you play. Every character helps, and high-level Classic Era characters help most.

## What you do

1. Unpack `CTJournal.zip`. Copy the folder `CTJournal` into `Interface/AddOns` of your game.
2. Start the game and log in. CTJournal starts by itself. It has nothing to set up.
3. Play as you like, for as long as you like. `/ctj` shows what is still wanted from this character.
4. Log out to the character screen. Only then does the game write the file.
5. Send the file `CTJournal.lua`. It is in `WTF/Account/<your account>/SavedVariables`. Put it in a zip file and attach that to a GitHub issue. Send only this file, not the folder: the folder name can show your account.

Would you like a guided tour? Install CheckThat too, open the text file in `tours` for your character, type `/ct`, press **Import a plan** and paste the text. Use `new` for level 1 to 5, `low` for level 6 to 39, `high` for level 40 and up, and `together` when you play with others. You can skip every step.

## What the file holds

It holds:

- the names of game functions and events with their answers, such as items, spells, quests, reputation, map position and where you are
- events around you, such as a spell of another player, without names
- calls that your other addons make to the same functions
- your class, race, level and game language, and a random number for each character

It does not hold names of players, realms or guilds, chat, your account name, your key bindings or graphics settings, the date, or how much money you have. When it leaves something out, it writes only the kind of value, such as "text". CTJournal never buys, sells, sends or deletes anything.

An issue on GitHub is public. Open the file in a text editor first if you want to check it.

When we add a file, a second check keeps only what the game itself wrote. Answers that differ from those of other characters stay side by side.

## What is wanted most

**Open questions** counts the functions, events and windows that CTJournal can note and that nobody has noted on the current version. *new*, *low* and *high* are the character groups above. One character is enough for each.

<!-- wanted: written by tools/journal.py -->

### Classic Era

| What to do | Open questions | Wanted from |
| :--- | :--- | :--- |
| Cast, fail and cancel | 90 | new, low, high |
| Do one quick quest | 50 | new, low, high |
| Say something (with other players) | 49 | low, high |
| Change gear and gain experience | 42 | new, low, high |
| Join and leave a group (with other players) | 41 | low, high |
| Move an item in your bags | 40 | new, low, high |
| Target and inspect | 35 | new, low, high |
| Win a fight | 34 | new, low, high |
| Let the journal read | 32 | new, low, high |
| Open a profession | 30 | low, high |
| Look at the friends window (with other players) | 25 | low, high |
| Spend a talent point | 24 | low, high |
| Open the guild window (with other players) | 21 | low, high |
| Walk into a city or an inn | 21 | new, low, high |
| Press the modifier keys | 18 | new, low, high |
| Fight a dungeon boss (with other players) | 18 | high |
| Duel, or play a battleground (with other players) | 16 | high |
| Call or dismiss your pet | 16 | low, high |
| Talk to someone with choices | 12 | new, low, high |
| Gain and lose an effect | 11 | new, low, high |
| Loot a monster | 11 | new, low, high |
| Learn one skill | 11 | low, high |
| Mount and dismount | 10 | high |
| Search in the group finder (with other players) | 9 | low, high |
| Buy, sell and buy back | 7 | new, low, high |
| Send and take mail | 6 | low, high |
| Die once, if you do not mind | 5 | new, low, high |
| Fly once | 5 | low, high |
| Search the auction house | 4 | low, high |
| Use your bank | 4 | low, high |
| Trade with a player (with other players) | 3 | low, high |
| Repair damaged gear | 2 | new, low, high |

### WoW Forever

| What to do | Open questions | Wanted from |
| :--- | :--- | :--- |
| Cast, fail and cancel | 233 | new, low, high |
| Do one quick quest | 157 | new, low, high |
| Move an item in your bags | 146 | new, low, high |
| Target and inspect | 118 | new, low, high |
| Change gear and gain experience | 108 | new, low, high |
| Join and leave a group (with other players) | 107 | low, high |
| Win a fight | 101 | new, low, high |
| Say something (with other players) | 89 | low, high |
| Walk into a city or an inn | 72 | new, low, high |
| Fight a dungeon boss (with other players) | 61 | high |
| Duel, or play a battleground (with other players) | 52 | high |
| Look at the friends window (with other players) | 51 | low, high |
| Spend a talent point | 51 | low, high |
| Open the guild window (with other players) | 49 | low, high |
| Gain and lose an effect | 48 | new, low, high |
| Let the journal read | 41 | new, low, high |
| Call or dismiss your pet | 35 | low, high |
| Send and take mail | 34 | low, high |
| Search in the group finder (with other players) | 33 | low, high |
| Press the modifier keys | 30 | new, low, high |
| Talk to someone with choices | 25 | new, low, high |
| Buy, sell and buy back | 24 | new, low, high |
| Loot a monster | 16 | new, low, high |
| Mount and dismount | 16 | high |
| Open a profession | 15 | low, high |
| Trade with a player (with other players) | 9 | low, high |
| Learn one skill | 9 | low, high |
| Use your bank | 8 | low, high |
| Die once, if you do not mind | 7 | new, low, high |
| Fly once | 7 | low, high |
| Search the auction house | 2 | low, high |
| Repair damaged gear | 2 | new, low, high |
<!-- /wanted -->

## For maintainers

`.venv/bin/python tools/journal.py pack` builds `build/CTJournal.zip` with the addon, the tours and this page. To add a file that somebody sent, see [The lasting probe](maintaining.md#the-lasting-probe). `journal.py page` updates the tables above.
