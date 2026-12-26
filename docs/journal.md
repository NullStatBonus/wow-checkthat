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
| Say something (with other players) | 38 | low, high |
| Cast, fail and cancel | 38 | new, low, high |
| Join and leave a group (with other players) | 36 | low, high |
| Change gear and gain experience | 23 | low, high |
| Do one quick quest | 19 | new, low, high |
| Win a fight | 15 | low, high |
| Open the guild window (with other players) | 15 | low, high |
| Target and inspect | 15 | new, low, high |
| Open a profession | 14 | low, high |
| Spend a talent point | 14 | low, high |
| Move an item in your bags | 12 | low, high |
| Fight a dungeon boss (with other players) | 12 | high |
| Duel, or play a battleground (with other players) | 11 | high |
| Talk to someone with choices | 10 | new, low, high |
| Walk into a city or an inn | 9 | new, low, high |
| Call or dismiss your pet | 9 | low, high |
| Mount and dismount | 8 | high |
| Gain and lose an effect | 7 | low, high |
| Look at the friends window (with other players) | 7 | low, high |
| Learn one skill | 7 | low, high |
| Search in the group finder (with other players) | 6 | low, high |
| Use your bank | 4 | low, high |
| Die once, if you do not mind | 4 | new, low, high |
| Let the journal read | 4 | low, high |
| Loot a monster | 3 | low, high |
| Fly once | 3 | low, high |
| Trade with a player (with other players) | 3 | low, high |
| Search the auction house | 2 | low, high |
| Send and take mail | 2 | low, high |
| Press the modifier keys | 1 | low, high |
| Repair damaged gear | 1 | new, low, high |
| Buy, sell and buy back | 1 | new, low, high |

### WoW Forever

| What to do | Open questions | Wanted from |
| :--- | :--- | :--- |
| Cast, fail and cancel | 68 | low |
| Join and leave a group (with other players) | 63 | low |
| Say something (with other players) | 56 | low |
| Win a fight | 45 | low |
| Do one quick quest | 44 | low |
| Look at the friends window (with other players) | 36 | low |
| Open the guild window (with other players) | 33 | low |
| Fight a dungeon boss (with other players) | 25 | high |
| Change gear and gain experience | 24 | low, high |
| Search in the group finder (with other players) | 23 | low |
| Send and take mail | 22 | low |
| Duel, or play a battleground (with other players) | 20 | high |
| Walk into a city or an inn | 15 | new, low |
| Spend a talent point | 15 | low |
| Call or dismiss your pet | 11 | low |
| Trade with a player (with other players) | 8 | low |
| Use your bank | 5 | low |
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
