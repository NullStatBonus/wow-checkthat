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

It holds the names of game functions and events with their answers, your class, race, level and language, a random number for each character, and the time between events.

It does not hold your name, realm, guild, friends, chat, account, settings or how much money you have. CTJournal never buys, sells, sends or deletes anything. It only notes what you do yourself. An issue on GitHub is public, so open the file in a text editor first if you want to check it.

When we add a file, a second check keeps only what the game itself wrote. Answers that differ from those of other characters stay side by side.

## What is wanted most

**Open questions** counts the functions, events and windows that nobody has noted on the current version. *new*, *low* and *high* are the character groups above. One character is enough for each.

<!-- wanted: written by tools/journal.py -->

### Classic Era

| What to do | Open questions | Wanted from |
| :--- | :--- | :--- |
| Cast, fail and cancel | 162 | new, low, high |
| Do one quick quest | 121 | new, low, high |
| Say something (with other players) | 107 | low, high |
| Target and inspect | 91 | new, low, high |
| Join and leave a group (with other players) | 77 | low, high |
| Change gear and gain experience | 75 | new, low, high |
| Move an item in your bags | 74 | new, low, high |
| Fight, and die once | 74 | new, low, high |
| Look at the friends window (with other players) | 53 | low, high |
| Open the guild window (with other players) | 50 | low, high |
| Walk into a city or an inn | 45 | new, low, high |
| Let the journal read | 43 | new, low, high |
| Send and take mail | 37 | low, high |
| Open a profession | 36 | low, high |
| Call and dismiss your pet | 33 | low, high |
| Duel, or play a battleground (with other players) | 31 | high |
| Press the modifier keys | 28 | new, low, high |
| Fight a dungeon boss (with other players) | 28 | high |
| Spend a talent point | 26 | low, high |
| Talk to someone with choices | 22 | new, low, high |
| Buy, sell and buy back | 22 | new, low, high |
| Search in the group finder (with other players) | 19 | low, high |
| Gain and lose an effect | 17 | new, low, high |
| Loot a monster | 16 | new, low, high |
| Trade with a player (with other players) | 13 | low, high |
| Learn one skill | 11 | low, high |
| Mount and dismount | 11 | high |
| Fly once | 10 | low, high |
| Use your bank | 8 | low, high |
| Search the auction house | 4 | low, high |
| Repair damaged gear | 0 | new, low, high |

### WoW Forever

| What to do | Open questions | Wanted from |
| :--- | :--- | :--- |
| Cast, fail and cancel | 242 | new, low, high |
| Move an item in your bags | 167 | new, low, high |
| Do one quick quest | 164 | new, low, high |
| Target and inspect | 127 | new, low, high |
| Join and leave a group (with other players) | 114 | low, high |
| Change gear and gain experience | 111 | new, low, high |
| Fight, and die once | 111 | new, low, high |
| Say something (with other players) | 108 | low, high |
| Fight a dungeon boss (with other players) | 76 | high |
| Walk into a city or an inn | 72 | new, low, high |
| Gain and lose an effect | 59 | new, low, high |
| Look at the friends window (with other players) | 57 | low, high |
| Duel, or play a battleground (with other players) | 52 | high |
| Open the guild window (with other players) | 51 | low, high |
| Let the journal read | 51 | new, low, high |
| Spend a talent point | 51 | low, high |
| Press the modifier keys | 38 | new, low, high |
| Call and dismiss your pet | 35 | low, high |
| Search in the group finder (with other players) | 34 | low, high |
| Send and take mail | 34 | low, high |
| Buy, sell and buy back | 26 | new, low, high |
| Talk to someone with choices | 25 | new, low, high |
| Open a profession | 16 | low, high |
| Loot a monster | 16 | new, low, high |
| Mount and dismount | 16 | high |
| Trade with a player (with other players) | 9 | low, high |
| Learn one skill | 9 | low, high |
| Use your bank | 8 | low, high |
| Fly once | 7 | low, high |
| Search the auction house | 2 | low, high |
| Repair damaged gear | 0 | new, low, high |
<!-- /wanted -->

## For maintainers

`.venv/bin/python tools/journal.py pack` builds `build/CTJournal.zip` with the addon, the tours and this page. To add a file that somebody sent, see [The lasting probe](maintaining.md#the-lasting-probe). `add` also updates the tables above.
