# CheckThat — Testing cookbook

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Copy-pasteable recipes for the problems WoW Classic addon developers hit most often. Run the Lua snippets on Classic Era and WoW Forever with `ct test MyAddon` ([Test your addon's Lua](addon-tests.md)).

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

## 3. Test combat lockdown and `[combat]` / `[mod]` state drivers

`ctx.combat(true)` fires `PLAYER_REGEN_DISABLED`, sets `InCombatLockdown()` to `true`, and immediately updates `[combat]` state drivers. `ctx.modifier("shift", true)` updates `IsShiftKeyDown()`, fires `MODIFIER_STATE_CHANGED`, and updates `[mod:shift]` drivers.

```lua
-- MyAddon/tests/test_combat.lua
local ct = ...

ct.test("hides action panel in combat and restores it afterward", function(ctx)
    local panel = ctx.ns.panel
    ctx.eq(panel:IsShown(), true, "visible out of combat")

    ctx.combat(true)
    ctx.eq(InCombatLockdown(), true, "in combat lockdown")
    ctx.eq(panel:IsShown(), false, "state driver hid panel in combat")

    ctx.combat(false)
    ctx.eq(InCombatLockdown(), false, "left combat")
    ctx.eq(panel:IsShown(), true, "panel returns after combat")
end)

ct.test("Shift modifier toggles tooltip detail state", function(ctx)
    ctx.modifier("shift", true)
    ctx.eq(IsShiftKeyDown(), true, "Shift held")
    ctx.modifier("shift", false)
    ctx.eq(IsShiftKeyDown(), false, "Shift released")
end)
```

## 4. Test SavedVariables migrations, `/reload`, and character switching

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

To test upgrades or damage against a file that WoW actually wrote, use `savedVariablesFile` with `ctx.quit()`, `ctx.crash()`, and `ctx.savedText()` ([Start from a saved variables file](addon-tests.md#start-from-a-saved-variables-file)).

## 5. Test slash commands, chat output, and chat filters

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

## 8. Test delayed server replies and Forever secret values

At offline level 11 (the default for `ct test`), server requests reply later and WoW Forever hides non-group unit identities in party and raid dungeons ([Level 11](offline-levels.md#level-11)).

- **Delayed server replies:** call `ctx.settle()` or `ctx.advance(seconds)` after a request such as `BuyMerchantItem` before checking money or bags. Use `ctx.server.plan`, `ctx.server.act`, `ctx.server.happen`, `ctx.server.orders`, and `ctx.server.log` to test failed, late, dropped, or reordered replies ([Shared server](offline-levels.md#shared-server)).
- **Forever secret values:** pass `secrets = true` in the test options (required on dual-client tests so `ctx.secretAnswers` returns `false` on Era instead of raising) and call `ctx.secretAnswers(frame, "IsVisible")` to verify that your addon guards secret widget values with `issecretvalue` before testing or comparing them ([Secret values](offline-levels.md#secret-values)).
