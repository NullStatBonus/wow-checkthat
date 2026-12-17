# client-census Specification

## Purpose
Record the game API for each client build and export it for offline simulation without changing player settings.

## Requirements

### Requirement: Census command records the names of the client
`/ct census` SHALL record, in `CheckThatDB.global.census`, every global name that the game itself defines (`issecurevariable(name)` true) with its Lua type, the members (name and type, one level deep, at most 2000 for each table, a cut table named in `truncated`) of each such table global whose name starts with a capital letter and that is not a frame (no userdata in slot 0), and the method names of sample widgets.

#### Scenario: Addon ownership
- **WHEN** the census checks ownership
- **THEN** a global that addon code last wrote SHALL be recorded in `insecure` with its type and no members; a table member that another addon defined SHALL NOT be recorded; the log SHALL count the insecure globals. When the client has no `issecurevariable`, or it does not accept a table, the census SHALL keep every name and be marked `unfiltered`; so SHALL it when `issecurevariable` gives no answer for a real key or table (the member is kept).

#### Scenario: Safe reads
- **WHEN** the census visits the client surface
- **THEN** it SHALL read tables with `rawget` and `next` only. It SHALL NOT change any setting or call any game action. It creates a few hidden sample frames, which disappear at reload. A member key that is not a plain identifier SHALL be left out. A widget type that CreateFrame refuses SHALL be listed as unavailable. It SHALL record the folder names of the loaded addons.

#### Scenario: Names recorded
- **WHEN** the player types `/ct census` out of combat and the walk completes
- **THEN** `census` (with its `build`) holds the globals, the tables, the widget methods, the unavailable types and the loaded addons

#### Scenario: Odd member keys
- **WHEN** a public table has a member keyed by a character name with a hyphen, or by a number
- **THEN** that member is not in the table's member list; a whole-number key is recorded in `keyed` as `#<n>` (rev 2), and a key with a hyphen is not recorded at all

### Requirement: Census rev 2 records the game data of the client
From 1.1.0 the census SHALL store `rev = 2`, `locale` and the recorded game data. It SHALL read only game-defined names using `rawget`, `next` and `getmetatable`. Readers that do not know a key SHALL ignore it.

#### Scenario: Revision 2 fields
- **WHEN** the client supplies the data
- **THEN** the census SHALL record `values` (each number and boolean global), `strings` (each string global whose name starts with a capital letter, at most 2000 characters, packed as "name" byte 31 "value" byte 30 into saved strings of at most 400 entries), `fields` (the number, boolean and string members, a string at most 500 characters, of each table and of each table one level down), `keyed` (the types of whole-number keys as `#<n>`), `nested` (the member types of each table one level down, at most 20000 tables), `enums` (the number values of each enum in `Enum`, which SHALL be read up to 10000 members), `proxies` (tables whose entries live in their metatable's `__index` table, read through it), `insecureMembers` (members another addon replaced), `frames` (each named frame's object type, protected flag and up to 40 child keys; a forbidden frame only as `forbidden`), `scripts` (the script handlers of each sample widget type from `HasScript`), `templates` (the XML template names and types from `C_XMLUtil.GetTemplates`, packed as strings are) and `skipped` (each table left out, with the reason). It SHALL also read Lua's `string`, `table`, `math`, `bit` and `coroutine` tables.

#### Scenario: Filtering and counts
- **WHEN** the walk finishes
- **THEN** a value, member key, nested key, frame child key or global name that holds the player's name, realm, guild or BattleTag name (at least 2 characters, any case) as a whole word SHALL be left out. It SHALL log `[census] enums <n> with <v> values` and `[census] values <n> strings <s> fields <f> nested <d> frames <r> templates <t> skipped <k>` before the done line.

#### Scenario: Game values recorded
- **WHEN** the walk completes on a client whose `WOW_PROJECT_ID` is 2
- **THEN** `values.WOW_PROJECT_ID` is 2 and `rev` is 2

#### Scenario: Private text left out
- **WHEN** a game string holds the player's name
- **THEN** it is not in `strings`

#### Scenario: Proxy table
- **WHEN** a table is empty and its metatable's `__index` is a table of entries (SlashCmdList)
- **THEN** its members are read from that table and its name is in `proxies`

### Requirement: Census runs in small steps and waits for combat
The walk SHALL work within a time budget of about 8 ms for each frame, or 250 reads when the client has no clock. A read is one name of the global table, one type, one candidate check or one table member, and the walk SHALL keep a cursor between frames for each of them (the global key list, the candidate scan, and the members of one table, at most 2000).

#### Scenario: Scheduling and read failure
- **WHEN** the walk encounters a missing timer or unreadable names
- **THEN** when the client cannot schedule a timer, the walk SHALL run in one pass and stop at combat, and SHALL NOT stay marked as running. When the global table cannot be read or changes during the walk, the walk SHALL stop, keep the stored census, log `[census] failed names unreadable`, clear its running state and say "The client census could not read the game's names. The saved census is unchanged."

#### Scenario: Busy or in combat
- **WHEN** a player starts a walk or enters combat
- **THEN** it SHALL refuse to start in combat with the line "Run /ct census after combat ends." It SHALL pause while the player is in combat and carry on at PLAYER_REGEN_ENABLED or at the next tick out of combat. A second start while one runs SHALL say "A client census is already running." and start nothing.

#### Scenario: Refused in combat
- **WHEN** the player types `/ct census` in combat
- **THEN** the line says to run it after combat and no walk starts

#### Scenario: Paused by combat
- **WHEN** combat starts during the walk
- **THEN** the walk stops, the log holds `[census] paused for combat` once, and the walk finishes after combat ends

#### Scenario: Several frames
- **WHEN** a walk needs more than one frame of budget
- **THEN** it continues on the next frame and the client is not blocked for the whole walk

### Requirement: Census replaces a build only when complete
The addon SHALL store a census only when the walk has visited every step. A walk that ends early SHALL leave the stored census unchanged. The addon SHALL keep one census for each client, the newest, and a complete walk SHALL replace it whatever its build. A timer of an ended walk SHALL do nothing. The walk SHALL log `[census] started <build>` and `[census] done <build> <n> globals <m> tables <k> widget types <a> addon`.

#### Scenario: Standard messages
- **WHEN** the loaded list contains only allowed addons
- **THEN** it SHALL say "Client census started. Wait for the completion message before you reload or log out." at the start and "Client census complete. Type /reload or log out to save it." at the end.

#### Scenario: Unfinished walk
- **WHEN** the older census of a build is stored and a new walk of the same build has not finished
- **THEN** the older census is still the stored one

#### Scenario: Finished walk
- **WHEN** the walk completes
- **THEN** it replaces the saved census, so only the newest one is kept

### Requirement: Census export writes one manifest for the stored census
`ct.py census` SHALL read the saved variables the same way `collect` finds them and write `tests/manifests/<client>-<build>.json` (or into `-o DIR`) for the census of each file, print each path, and exit 0. The client SHALL be `era` for an interface below 16000 and `forever` otherwise. It SHALL leave out the names that start with the folder name of a loaded addon other than a Blizzard one only when the census is marked `unfiltered`.

#### Scenario: Missing capture
- **WHEN** there is no census
- **THEN** the command SHALL exit 1 with "Run /ct census, wait for completion, type /reload, then copy SavedVariables again."

#### Scenario: Manifest fields
- **WHEN** the exporter writes the client record
- **THEN** the manifest SHALL hold `format`, `client`, `build`, `interface`, `date`, `addons`, `globals`, `tables`, `widgets` (sorted by the command), `unavailable` and `truncated`, and for a rev 2 census also `rev`, `locale`, `values`, `strings` (unpacked to name and value), `enums`, `keyed`, `fields`, `nested`, `insecureMembers`, `proxies`, `frames` (`kind`, `protected`, `keys`, or `forbidden`), `scripts`, `templates` (name to type) and `skipped`.

#### Scenario: Manifest written
- **WHEN** the saved variables hold a census of build 1.15.9.70576 with interface 11509
- **THEN** `era-1.15.9.70576.json` is written and its path is printed

#### Scenario: No census
- **WHEN** the saved variables hold no census
- **THEN** the command exits 1 and prints how to make one

### Requirement: Census diff lists changed names
`ct.py census --diff OLD NEW` SHALL print each name only in NEW with `+`, each name only in OLD with `-` and each name whose type changed as `~ name: old -> new`, for globals, table members and widget methods, then a count line. It SHALL exit 1 when a manifest cannot be read.

#### Scenario: Differences
- **WHEN** NEW adds a global, drops one and changes the type of a third
- **THEN** one `+`, one `-` and one `~` line print, followed by "1 added, 1 removed, 1 changed type"

### Requirement: Census rev 3 records fixed client values
At the end of a complete walk the census SHALL record, as rev 3, the no-argument answers of the functions on `Census.RETURNS`, each console variable's default, each named font object's font, the item quality colours and the tables on `Census.LOWER_TABLES`, leaving out any value that holds private text. `ct census` SHALL write these keys to the manifest, and the client slice SHALL carry them.

#### Scenario: Fixed values
- **WHEN** a census completes on a client that answers `IsPublicBuild` with true and has the CVar `minimapZoom` with default "0"
- **THEN** the stored census has `rev = 3`, `returns.IsPublicBuild` true, and the CVar default, and the log has the returns line

#### Scenario: Private text
- **WHEN** an answer or a CVar name holds the player's name
- **THEN** it is left out

### Requirement: Census rev 4 records frame object types
At the end of a complete walk the census SHALL record, as rev 4, `objTypes`: for each named frame whose own metatable's `GetObjectType` answers a type other than its kind, that type. `ct census` SHALL set it on the frame entry of the manifest as `objType`, and the client slice SHALL carry it. A rev 3 record SHALL read as before.

#### Scenario: ChatFrame1
- **WHEN** a census completes on a client where `ChatFrame1:GetObjectType()` answers "Frame" and its metatable's `GetObjectType` answers "ScrollingMessageFrame"
- **THEN** the stored census has `rev = 4` and `objTypes.ChatFrame1` "ScrollingMessageFrame", and `UIParent` has no entry

### Requirement: Warn about other loaded addons
The command SHALL check loaded companions at start and completion without blocking a diagnostic capture or listing names in chat.

#### Scenario: Late addon load
- **WHEN** another addon loads during the walk
- **THEN** completion warns that other addons are loaded and still records the census

#### Scenario: Unknown list
- **WHEN** the client cannot report loaded addons
- **THEN** the player sees that the list could not be checked

### Requirement: Consolidated read-only evidence

The development probe SHALL collect a fixed set of queries on request without executing user-supplied names. The probe SHALL keep a completed snapshot per build separate from the client census.

#### Scenario: Combat or cancellation
- **WHEN** the character enters combat during a scan
- **THEN** the scan pauses and cancellation retains prior completed results

#### Scenario: A call fails
- **WHEN** one query fails or returns a private value
- **THEN** the scan continues without storing private text or error messages

### Requirement: Finder coverage gates
Coverage planning SHALL apply build-matched dungeon and raid availability separately to exclusive choice queries while retaining shared calls.

#### Scenario: Only raid finder is unavailable
- **WHEN** the matching build records dungeon finder enabled and raid finder disabled
- **THEN** only the raid choice order is deferred among finder choices
- **AND** shared lock, role and scenario queries stay active

#### Scenario: Stale capture
- **WHEN** the capture build differs from the inventory
- **THEN** both choice lists remain active

### Requirement: Loaded UI gap reports
Pinned UI setup SHALL report bootstrap file status and rank candidate calls to active stubs and defaults by distinct loaded file count.

#### Scenario: A skipped file contains a call
- **WHEN** only a skipped file contains a call
- **THEN** the file report identifies the skip and the call contributes no rank

#### Scenario: Widget and global names coincide
- **WHEN** a loaded file invokes a widget method using colon syntax
- **THEN** the global of the same name gains no reference from that call
- **AND** the scan changes no coverage classifications
