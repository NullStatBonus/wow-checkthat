# CheckThat — Testing cookbook

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Copy-pasteable recipes for the problems WoW Classic Era and WoW Forever addon developers hit most often. Run the Lua snippets on both clients with `ct test MyAddon` ([Test your addon's Lua](addon-tests.md)).

## 1. Test an Era vs. Forever API split

Blizzard removed many top-level globals on WoW Forever in favor of `C_*` namespaces: for example, Classic Era has both `GetItemInfo` and `C_Item.GetItemInfo`, while Forever has only `C_Item.GetItemInfo`; similarly, Forever uses `C_AuctionHouse` where Era uses `GetAuctionItemInfo`. Check `ct.client` at file scope so you only mock APIs that exist on the running client—mocking a missing function fails the load.

```lua
-- MyAddon/tests/test_item_api.lua
local ct = ...

local itemApi = ct.client == "forever" and "C_Item.GetItemInfo" or "GetItemInfo"

ct.test("reads item name on both clients", {
    mocks = {
        [itemApi] = {
            { args = { 6948 }, returns = { "Hearthstone", "|cffffffff|Hitem:6948|h[Hearthstone]|h|r", 1 } },
        },
    },
}, function(ctx)
    ctx.eq(ctx.ns.GetItemName(6948), "Hearthstone", "item name")
    ctx.eq(ctx.mockCalls(itemApi), 1, "mock called once")
end)

ct.test("uses Forever auction house API when available", { clients = { "forever" } }, function(ctx)
    ctx.mock("C_AuctionHouse.HasFullBrowseResults", { returns = { true } })
    ctx.eq(ctx.ns.IsBrowseComplete(), true, "Forever browse check")
end)
```

If your addon reads a game rule or another `C_*` value during login before the test body runs, seed it with the `clientState` option ([Test options](addon-tests.md#test-options-saved-variables-mocks-combat-and-clients)).

## 2. Test async item-data loading (`uncachedItems`)

Items that are not yet cached return `nil` on the first `GetItemInfo` / `C_Item.GetItemInfo` call and arrive asynchronously via `GET_ITEM_INFO_RECEIVED`, `ITEM_DATA_LOAD_RESULT`, or `Item:CreateFromItemID(id):ContinueOnItemLoad(fn)`. Use `uncachedItems` and `ctx.advance(0)` to deliver the response on the same frame before the clock advances.

```lua
-- MyAddon/tests/test_async_item.lua
local ct = ...

ct.test("retries after uncached item data arrives", {
    uncachedItems = { 13262 },
}, function(ctx)
    local loaded = false
    local item = Item:CreateFromItemID(13262)
    item:ContinueOnItemLoad(function()
        loaded = true
    end)

    -- First-call callbacks never fire synchronously, even if cached.
    -- At level 10 and up, calling ContinueOnItemLoad again inside a callback of the same item runs at once.
    ctx.eq(loaded, false, "not loaded yet")

    -- Deliver queued item data in the same frame.
    ctx.advance(0)
    ctx.eq(loaded, true, "callback ran after item load")
end)

ct.test("handles a failed item load cleanly", function(ctx)
    -- Item IDs above 9999999 simulate missing items at level 9 and up.
    C_Item.RequestLoadItemDataByID(999999999)
    ctx.advance(0)
    ctx.eq(ctx.ns.LastError, nil, "no crash on failed item load")
end)
```

## 3. Protected frames, `SecureActionButtonTemplate`, combat lockdown, and state drivers

`ctx.combat(true)` fires `PLAYER_REGEN_DISABLED`, sets `InCombatLockdown()` to `true`, and immediately updates `[combat]` state drivers. Clicking a `SecureActionButtonTemplate` button with `ctx.click(btn)` executes its `macrotext` slash lines when `type` is `"macro"`. Protected frame mutations in combat are blocked and fire `ADDON_ACTION_BLOCKED`, which `ctx.assertClean()` catches.

```lua
-- MyAddon/tests/test_combat.lua
local ct = ...

ct.test("hides action panel in combat and restores it afterward", function(ctx)
    local panel = ctx.ns.panel
    ctx.eq(panel:IsShown(), true, "visible out of combat")

    ctx.combat(true)
    ctx.eq(InCombatLockdown(), true, "in combat lockdown")
    ctx.eq(panel:IsShown(), false, "state driver hid panel in combat")

    -- Addon code that skips protected changes during combat triggers no ADDON_ACTION_BLOCKED.
    ctx.ns.SafeRefresh()
    ctx.assertClean()

    ctx.combat(false)
    ctx.eq(InCombatLockdown(), false, "left combat")
    ctx.eq(panel:IsShown(), true, "panel returns after combat")
end)

ct.test("secure macro button runs its macrotext when clicked", function(ctx)
    local btn = CreateFrame("Button", "MySecureBtn", UIParent, "SecureActionButtonTemplate")
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("macrotext", "/my status")
    ctx.click(btn)

    local lines = ctx.said()
    ctx.ok(#lines > 0, "macrotext invoked slash command")
    ctx.assertClean()
end)

ct.test("Shift modifier toggles tooltip detail state", function(ctx)
    ctx.modifier("shift", true)
    ctx.eq(IsShiftKeyDown(), true, "Shift held")
    ctx.modifier("shift", false)
    ctx.eq(IsShiftKeyDown(), false, "Shift released")
end)
```

## 4. SavedVariables migrations, `/reload`, character switching, and corrupt files

Seed older saved data with `savedVariables`, trigger a `/reload` with `ctx.reload()`, and switch characters with `perCharacter` + `ctx.reload({ character = ... })` to verify account-wide vs. per-character persistence.

```lua
-- MyAddon/tests/test_persistence.lua
local ct = ...

ct.test("migrates v1 saved variables and keeps them across /reload", {
    savedVariables = {
        MyAddonDB = { schemaVersion = 1, enabled = true },
    },
}, function(ctx)
    ctx.eq(MyAddonDB.schemaVersion, 2, "migrated on login")
    ctx.eq(MyAddonDB.enabled, true, "existing setting preserved")

    ctx.reload()
    ctx.eq(MyAddonDB.schemaVersion, 2, "migration survives reload")
end)

ct.test("keeps account data shared and per-character data separate", {
    savedVariables = {
        MyAddonDB = { sharedNote = "hello" },
        MyAddonCharDB = { role = "main" },
    },
    perCharacter = {
        ["Alt-Realm"] = { MyAddonCharDB = { role = "alt" } },
    },
}, function(ctx)
    MyAddonDB.sharedNote = "updated"
    ctx.reload({ character = { name = "Alt" } })

    ctx.eq(UnitName("player"), "Alt", "logged in as Alt")
    ctx.eq(MyAddonCharDB.role, "alt", "Alt keeps its own per-character data")
    ctx.eq(MyAddonDB.sharedNote, "updated", "account data carried over")
end)
```

To test upgrades, corrupt files, or `.bak` recovery against a file WoW actually wrote, place an anonymized copy beside your test file and use `savedVariablesFile` with `ctx.quit()`, `ctx.crash()`, and `ctx.savedText()` ([Start from a saved variables file](addon-tests.md#start-from-a-saved-variables-file)):

```lua
-- MyAddon/tests/test_saved_file.lua
local ct = ...

ct.test("recovers from a truncated saved file and persists clean defaults", {
    savedVariablesFile = "fixtures/corrupt-v1.lua",
}, function(ctx)
    -- A damaged file loads nothing (as in live WoW), so defaults initialize cleanly.
    ctx.eq(MyAddonDB.schemaVersion, 2, "initialized defaults after corrupt file")

    ctx.quit() -- saves current variables to memory, then logs in again
    MyAddonDB.unsavedScratch = "lost on crash"
    ctx.crash() -- restarts from the last clean save, discarding unsaved changes

    ctx.eq(MyAddonDB.unsavedScratch, nil, "unsaved change dropped on crash")
    ctx.ok(ctx.savedText():find('["schemaVersion"] = 2,', 1, true), "saved text contains migrated version")
end)
```

When the primary file is missing and a `.bak` copy sits beside it, WoW Forever loads the `.bak` copy while Classic Era starts empty.

## 5. Slash commands, chat output, and chat filters

Use `ctx.slash` to invoke your addon's slash handler just like the chat edit box, `ctx.said()` to inspect chat output (including `print` and filtered `CHAT_MSG_` lines), and `ctx.sent()` to verify outgoing `SendChatMessage` calls.

```lua
-- MyAddon/tests/test_chat.lua
local ct = ...

ct.test("/my status prints a summary line to chat", function(ctx)
    ctx.slash("/my status")
    local lines = ctx.said()
    ctx.ok(#lines > 0, "printed at least one line")
    ctx.ok(lines[#lines]:find("MyAddon:", 1, true), "chat line starts with addon prefix")
end)

ct.test("chat filter hides matching whisper lines", function(ctx)
    -- Use ctx.state incomingChat instead of raw ctx.fire so Era (17 args) and Forever (18 args) both match.
    ctx.state({
        incomingChat = {
            distribution = "WHISPER",
            name = "Bob-Realm",
            guid = "Player-1-0001",
            lineID = 1,
            text = "secret keyword",
        },
    })
    for _, line in ipairs(ctx.said()) do
        ctx.ok(not line:find("secret keyword", 1, true), "filtered line did not reach chat")
    end
end)
```

## 6. Record a real WoW API call with CTProbe and replay it

Instead of hand-guessing multi-return Blizzard APIs, capture the real values once in game with CTProbe ([Record your own calls](offline-and-recordings.md#record-your-own-calls)):

1. Copy `CTProbe` into `Interface/AddOns/`, log in, and run:
   ```text
   /ctp record C_Item.GetItemNameByID(6948)
   /reload
   ```
2. Export the recording into your repo:
   ```sh
   ct recordings --src "<WoW>/_forever_/WTF/Account/<acct>/SavedVariables/CTProbe.lua" -o MyAddon/recordings --merge
   ```
3. Replay it in `ct test MyAddon --recordings MyAddon/recordings`:

```lua
-- MyAddon/tests/test_recorded_api.lua
local ct = ...

ct.test("replays recorded item name on Forever", {
    clients = { "forever" },
    mocks = {
        ["C_Item.GetItemNameByID"] = { { recording = "C_Item.GetItemNameByID(6948)" } },
    },
}, function(ctx)
    ctx.eq(C_Item.GetItemNameByID(6948), "Hearthstone", "recorded answer")
end)
```

To change a mock mid-test (for example, money dropping after a purchase), call `ctx.mock("GetMoney", { returns = { 990000 } })` inside the test function.

## 7. Check for clipped labels and blocked buttons

[Copy the example into a working folder](visual-setup.md#preview-a-test-without-installing-playwright). Record its offline widget states.

```sh
ct test examples/RowCheck --render build/row-view --capture-interval 250
```

Open `build/row-view/index.html`. Select either client and the `last row survives reload` test. Inspect the final label and scroll area for clipping. You can inspect this capture without installing Playwright.

For automated browser checks, [install Playwright and Chromium](visual-setup.md#install-the-browser-once) and run the plan from the same working folder.

```sh
ct check-plan examples/RowCheck examples/RowCheck/plans/rendered.yaml --visual --visual-profile synthetic --build-dir build/rows-rendered --out build/rows-rendered.json
```

Look for both clients to pass the selection and restored-label cards. The browser hits the bound button, drives its Lua callback, and checks the label's rendered text, clipping and paint after reload. Use the [rendered card binding example](visual-setup.md#verify-rendered-plan-cards) and the default local asset profile for your own addon. An incomplete or failed required visual check blocks handoff. Native drawing and protected input still require game checks.

To explore a UI before writing those assertions, [drive a paused Lua test in the browser](visual-setup.md#drive-a-paused-test). For repeatable screenshot comparisons on approved scenes, see [Compare approved screenshots](visual-setup.md#compare-approved-screenshots).

## 8. Delayed server replies, races, and event orders (Level 11)

At offline level 11 (the default for `ct test`), supported server requests reply later on the test clock rather than mutating money or bags synchronously ([Shared server](offline-levels.md#shared-server)). Test competing players (`ctx.server.act`), server failures or dropped replies (`ctx.server.plan`), and every recorded event order (`ctx.server.orders`).

```lua
-- MyAddon/tests/test_vendor_race.lua
local ct = ...

ct.test("does not record a purchase when another player buys the last stock", {
    server = { delay = 0.4 },
}, function(ctx)
    ctx.character({
        money = 100,
        bags = { [0] = { size = 16, slots = {} } },
        merchant = {
            name = "Test Vendor",
            items = { { id = 42, name = "Limited Arrow", price = 10, numAvailable = 1 } },
        },
    })

    BuyMerchantItem(1)
    ctx.server.act("OtherPlayer", "buy", { item = 42 }) -- another player buys it first
    ctx.settle()

    ctx.eq(GetMoney(), 100, "money unchanged after failed purchase")
    ctx.eq(ctx.server.log()[1].result, "sold-out", "server refused with sold-out")
end)

ct.test("handles every recorded buy event order", function(ctx)
    local orders = ctx.server.orders("buy")
    ctx.ok(#orders >= 1, "at least one recorded buy order")

    for _, entry in ipairs(orders) do
        ctx.character({
            money = 100,
            bags = { [0] = { size = 16, slots = {} } },
            merchant = {
                name = "Test Vendor",
                items = { { id = 42, name = "Arrow", price = 10, numAvailable = -1 } },
            },
        })
        ctx.server.plan("buy", { order = entry.name })
        BuyMerchantItem(1)
        ctx.settle()
        ctx.eq(GetMoney(), 90, "money settled for order " .. entry.name)
    end
end)
```

## 9. Dual-client Forever secret values

On WoW Forever, non-group unit identities inside party/raid dungeons and marked widget answers can be **secret values** that raise errors on boolean tests, comparisons, or table indexing unless guarded with `issecretvalue(v)`. Always pass `secrets = true` in dual-client tests so `ctx.secretAnswers` returns `false` on Classic Era instead of raising ([Secret values](offline-levels.md#secret-values)).

```lua
-- MyAddon/tests/test_secrets.lua
local ct = ...

ct.test("frame scanner skips secret widget answers safely on both clients", {
    secrets = true,
}, function(ctx)
    local foreign = CreateFrame("Frame", nil, UIParent)
    local armed = ctx.secretAnswers(foreign, "IsVisible", "GetFrameLevel")

    if ct.client == "forever" then
        ctx.eq(armed, true, "secret answers armed on Forever")
        ctx.eq(issecretvalue(foreign:IsVisible()), true, "IsVisible returns a secret value")
    else
        ctx.eq(armed, false, "Era has no secret frame answers")
    end

    -- Addon helper must check issecretvalue() before testing `if child:IsVisible() then`.
    ctx.ns.ScanChildren(UIParent)
    ctx.assertClean()
end)

ct.test("handles secret dungeon nameplate names on Forever", {
    clients = { "forever" },
}, function(ctx)
    ctx.character({
        instance = { type = "party" },
        nameplates = { { unit = "nameplate1", name = "Dungeon Mob", guid = "Creature-0-0-0-0-1234-00000001" } },
    })

    -- Level 11 hides non-group unit identities automatically in party/raid instances on Forever.
    local name = UnitName("nameplate1")
    ctx.eq(issecretvalue(name), true, "dungeon nameplate name is secret")
    ctx.ns.OnNameplateAdded("nameplate1")
    ctx.assertClean()
end)
```

## 10. Test two addons together and optional dependencies

One `ct test` invocation targets one addon folder, and at offline levels 8+ sibling `Dependencies`, `RequiredDeps`, and installed `OptionalDeps` load automatically before the target addon.

To test how two independent addons interact without changing either addon's shipped TOC files, create a small test-only host folder (`PairHost/`) beside both addon folders:

```text
workspace/
├── BagStore/            # Addon A (exposes global BagStoreAPI)
├── BagReader/           # Addon B (listens for BAG_UPDATE, calls BagStoreAPI)
└── PairHost/            # Test-only host addon (not shipped)
    ├── PairHost_Vanilla.toc
    ├── PairHost_Camelot.toc
    ├── Main.lua         # empty file
    └── tests/
        └── test_pair.lua
```

Give `PairHost/` one TOC per client listing both addons in `## RequiredDeps:`:

```ini
## PairHost/PairHost_Vanilla.toc
## Interface: 11509
## Title: PairHost
## Version: 0.1.0
## RequiredDeps: BagStore, BagReader

Main.lua
```

```ini
## PairHost/PairHost_Camelot.toc
## Interface: 16001
## Title: PairHost
## Version: 0.1.0
## RequiredDeps: BagStore, BagReader

Main.lua
```

Write the interaction test in `PairHost/tests/test_pair.lua`:

```lua
-- PairHost/tests/test_pair.lua
local ct = ...

ct.test("BagReader forwards BAG_UPDATE bag ID to BagStore", function(ctx)
    ctx.eq(C_AddOns.IsAddOnLoaded("BagStore"), true, "BagStore loaded")
    ctx.eq(C_AddOns.IsAddOnLoaded("BagReader"), true, "BagReader loaded")

    ctx.fire("BAG_UPDATE", 2)
    ctx.eq(BagStoreAPI.LastBag(), 2, "BagReader passed bag 2 to BagStore")
    ctx.assertClean()
end)
```

Run it on both clients from `workspace/`:

```sh
ct test PairHost --client both --strict
```

**Verify the test catches a real break:** temporarily change `BagReader` to forward the wrong bag ID (for example `BagStoreAPI.Record(bag + 1)`), re-run `ct test PairHost --client both --strict`, confirm **both** Classic Era and WoW Forever fail on `"BagReader passed bag 2 to BagStore"`, and restore `BagReader`.

**Optional dependencies and CheckThat load order:**
- Pass `--no-optional-deps` on the CLI or `optionalDeps = false` in a test's options to verify your addon works cleanly when sibling `OptionalDeps` are absent.
- Use `checkThat = "early"` (default), `"late"`, `"missing"`, `"installed"`, or `{ api = 5 }` to test every CheckThat load-order and API-version combination ([Test your CheckThat integration](addon-tests.md#test-your-checkthat-integration)).
- To isolate a `LibStub` library without loading a second addon, stub it in `mocks` or inside the test body before calling your addon entry point.

**What this does not cover:**
- `ct test PairHost` does **not** run `BagStore`'s or `BagReader`'s own `tests/` suites—continue running `ct test BagStore` and `ct test BagReader` separately.
- It validates local single-client interactions only; it does **not** emulate cross-player network delivery between two WoW clients.

## 11. Test Ace3 addons (`AceAddon-3.0`, `AceDB-3.0`, `AceConsole-3.0`)

CheckThat loads embedded `Libs/` listed in your TOC or `embeds.xml` directly—including real `LibStub`, `CallbackHandler-1.0`, `AceAddon-3.0`, `AceEvent-3.0`, `AceDB-3.0`, `AceConsole-3.0`, and `AceConfigRegistry-3.0`.

> **`.pkgmeta` externals note:** If your repository fetches Ace3 via `.pkgmeta` `externals:` rather than committing `Libs/`, populate `Libs/` first (for example via the BigWigs packager or a local dev copy) so `ct test` finds the files listed in `embeds.xml`.

```lua
-- MyAceAddon/tests/test_ace_profiles.lua
local ct = ...

ct.test("AceDB profile switch persists across /reload", function(ctx)
    local addon = LibStub("AceAddon-3.0"):GetAddon("MyAceAddon")
    addon.db:SetProfile("Raid")
    addon.db.profile.alertVolume = 80

    ctx.slash("/myace status")
    local lines = ctx.said()
    ctx.ok(lines[#lines]:find("Raid", 1, true), "slash command reports active profile")

    ctx.reload()
    local reloaded = LibStub("AceAddon-3.0"):GetAddon("MyAceAddon")
    ctx.eq(reloaded.db:GetCurrentProfile(), "Raid", "profile survives reload")
    ctx.eq(reloaded.db.profile.alertVolume, 80, "profile value survives reload")
end)
```

## 12. Tooltips on Era (`OnTooltipSetItem`) vs. Forever (`TooltipDataProcessor`)

Classic Era fires `GameTooltip`'s `OnTooltipSetItem` script, while WoW Forever raises if you register `OnTooltipSetItem` and instead dispatches `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)`. Branch in addon code on `TooltipDataProcessor` existence (never client name), and test both clients with `GameTooltip:SetItemByID` and `ctx.tooltipLines()`:

```lua
-- MyAddon/tests/test_tooltip.lua
local ct = ...

ct.test("appends vendor note to item tooltips on both clients", function(ctx)
    GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
    GameTooltip:SetItemByID(6948)

    local lines = ctx.tooltipLines()
    local found = false
    for _, line in ipairs(lines) do
        if line.left and line.left:find("MyAddon Note", 1, true) then
            found = true
        end
    end
    ctx.eq(found, true, "custom tooltip line added on " .. ct.client)
end)
```

## 13. Timers, debouncing, and `OnUpdate` (`C_Timer`, `ctx.advance`)

`ctx.advance(seconds)` advances `GetTime()`, `time()`, `GetTimePreciseSec()`, and `debugprofilestop()`, running visible `OnUpdate` handlers in 1/32-second frames and executing due `C_Timer.After`, `NewTimer`, and `NewTicker` callbacks in due-time order.

```lua
-- MyAddon/tests/test_timers.lua
local ct = ...

ct.test("debounces rapid bag updates into one scan", function(ctx)
    ctx.fire("BAG_UPDATE", 0)
    ctx.advance(0.1)
    ctx.fire("BAG_UPDATE", 0)
    ctx.advance(0.1)
    ctx.eq(ctx.ns.ScanCount, 0, "still waiting for 0.25s debounce window")

    ctx.advance(0.2)
    ctx.eq(ctx.ns.ScanCount, 1, "coalesced into one scan")
end)

ct.test("nested C_Timer.After(0) runs on the next frame, not synchronously", function(ctx)
    local log = {}
    C_Timer.After(0, function()
        log[#log + 1] = "first"
        C_Timer.After(0, function()
            log[#log + 1] = "second"
        end)
    end)

    ctx.advance(0.01) -- runs first frame; nested After(0) schedules for the following frame
    ctx.eq(#log, 1, "only outer timer ran in frame 1")

    ctx.advance(0.05) -- advances past the next 1/32s frame
    ctx.same(log, { "first", "second" }, "nested timer ran on next frame")
end)
```

## 14. Hooking Blizzard windows (`SettingsPanel`, Merchant, Auction House)

At offline level 10+ (default level 11), real Blizzard UI windows load from the copy fetched by `ct setup --ui-source` ([Blizzard windows](stock-windows.md)). Open them with normal game APIs and click controls with `ctx.click`.

```lua
-- MyAddon/tests/test_settings_panel.lua
local ct = ...

ct.test("opens addon category in SettingsPanel and toggles checkbox", function(ctx)
    Settings.OpenToCategory(ctx.ns.categoryID)
    ctx.eq(SettingsPanel:IsShown(), true, "SettingsPanel opened")

    local checkbox = ctx.ns.enableCheckbox
    if checkbox then
        ctx.click(checkbox)
        ctx.eq(MyAddonDB.enabled, false, "checkbox click toggled saved setting")
    end
    ctx.assertClean()
end)
```

> **Auction window attribution note:** At level 11, opening Blizzard's auction window triggers background queries that are excluded from confidence penalties (`windowAnswers`) unless your addon calls an auction API, handles auction-list events, or your test calls `ctx.state()` with no arguments ([Queries of Blizzard's auction window](offline-levels.md#queries-of-blizzards-auction-window)).

## 15. Combat log, mutation testing (`ct mutate`), and saved-data budgets

### Combat log (`COMBAT_LOG_EVENT_UNFILTERED`)

At level 9+, `ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", ...)` delivers zero event arguments to handlers (matching live Classic Era and Forever) and stores the arguments for `CombatLogGetCurrentEventInfo()`:

```lua
-- MyAddon/tests/test_combatlog.lua
local ct = ...

ct.test("counts SPELL_CAST_SUCCESS events from CombatLogGetCurrentEventInfo", function(ctx)
    ctx.fire(
        "COMBAT_LOG_EVENT_UNFILTERED",
        1764028800, "SPELL_CAST_SUCCESS", false,
        "Player-0000-00000001", "Tester", 0x511, 0,
        "", nil, 0x80000000, 0,
        133, "Fireball", 0x04
    )
    ctx.eq(ctx.ns.CastCount, 1, "recorded Fireball cast")
end)
```

### Checking test strength with `ct mutate` and `tests/faults.json`

Run `ct mutate` to mutate single lines of your addon Lua and reveal survivors no `ct test` assertion catches ([Mutation testing](verification.md#mutation-testing-ct-mutate)):

```sh
ct mutate MyAddon --limit 100
ct mutate MyAddon --files "Core/*.lua" --client both
```

For targeted regression proofs in CI, add deliberate single-change faults in `MyAddon/tests/faults.json` and run `ct verify-addon --faults` ([Check that a test catches a known defect](verification.md#break-the-counter-in-a-copy)).

### Enforcing saved-data and clean-session budgets

Guard against unbounded SavedVariables growth and silent taint or blocked actions inside `ct test`:

```lua
-- MyAddon/tests/test_budgets.lua
local ct = ...

ct.test("caps debug log size in SavedVariables and leaves no taint", function(ctx)
    for i = 1, 500 do
        ctx.ns.Log("entry " .. i)
    end
    ctx.quit()

    local bytes = #ctx.savedText()
    ctx.ok(bytes < 32768, "SavedVariables stayed under 32 KB (got " .. bytes .. ")")
    ctx.assertClean()
end)
```
