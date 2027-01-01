# Offline test reference for ct test

Full contract: `docs/addon-tests.md` in the toolkit. Read it before you use a `ctx` call that is not shown here. Every sample below runs.

## Sample addon

Both TOC files (interface 11509 for Era, 16001 for Forever) list `## SavedVariables: NotePadDB` and `Core.lua`.

<!-- file: NotePad/NotePad_Vanilla.toc -->
```toc
## Interface: 11509
## Title: NotePad
## Version: 1.0.0
## SavedVariables: NotePadDB
Core.lua
```

<!-- file: NotePad/NotePad_Camelot.toc -->
```toc
## Interface: 16001
## Title: NotePad
## Version: 1.0.0
## SavedVariables: NotePadDB
Core.lua
```

<!-- file: NotePad/Core.lua -->
```lua
local name = ...

local window = CreateFrame("Frame", "NotePadWindow", UIParent)
window:SetSize(300, 160)
window:SetPoint("CENTER")
window:Hide()

local edit = CreateFrame("EditBox", "NotePadEdit", window)
edit:SetSize(200, 24)
edit:SetPoint("TOP")
edit:SetAutoFocus(false)
edit:SetScript("OnTextChanged", function(self)
    NotePadDB.text = self:GetText()
end)

local mute = CreateFrame("CheckButton", "NotePadMute", window, "UICheckButtonTemplate")
mute:SetPoint("BOTTOMLEFT")
mute:SetScript("OnClick", function(self) NotePadDB.mute = self:GetChecked() and true or false end)

local save = CreateFrame("Button", "NotePadSave", window)
save:SetSize(80, 24)
save:SetPoint("BOTTOMRIGHT")
save:SetScript("OnClick", function() NotePadDB.saved = NotePadDB.text end)

window:SetScript("OnSizeChanged", function(_, width) NotePadDB.width = width end)

window:RegisterEvent("ADDON_LOADED")
window:SetScript("OnEvent", function(_, _, arg)
    if arg == name then
        NotePadDB = NotePadDB or { text = "", mute = false }
    end
end)

SLASH_NOTEPAD1 = "/notepad"
SlashCmdList["NOTEPAD"] = function(msg)
    if msg == "later" then
        C_Timer.After(2, function() print("NotePad: reminder") end)
    else
        window:Show()
    end
end
```

## Tests

<!-- file: NotePad/tests/test_notepad.lua -->
```lua
local ct = ...

ct.test("typed text is stored and survives a reload", function(ctx)
    ctx.slash("/notepad")
    ctx.type(NotePadEdit, "milk")
    ctx.eq(NotePadDB.text, "milk", "stored text")
    ctx.reload()
    ctx.eq(NotePadDB.text, "milk", "text after reload")
end)

ct.test("SetText reports on the next frame", function(ctx)
    ctx.slash("/notepad")
    ctx.advance(0.1)
    NotePadEdit:SetText("eggs")
    ctx.eq(NotePadDB.text, "", "not yet")
    ctx.advance(0.1)
    ctx.eq(NotePadDB.text, "eggs", "after one frame")
end)

ct.test("a click flips the check box", function(ctx)
    ctx.slash("/notepad")
    ctx.click(NotePadMute)
    ctx.eq(NotePadDB.mute, true, "muted")
    ctx.click(NotePadMute)
    ctx.eq(NotePadDB.mute, false, "unmuted")
end)

ct.test("a disabled Save button saves nothing", function(ctx)
    ctx.slash("/notepad")
    ctx.type(NotePadEdit, "milk")
    NotePadSave:Disable()
    NotePadSave:Click()
    ctx.eq(NotePadDB.saved, nil, "not saved")
end)

ct.test("a new width arrives on a size read or the next frame", function(ctx)
    ctx.slash("/notepad")
    ctx.advance(0.1)
    NotePadWindow:SetWidth(400)
    ctx.advance(0.1)
    ctx.eq(NotePadDB.width, 400, "width handler")
end)

ct.test("/notepad later reminds after two seconds", function(ctx)
    local before = #ctx.said()
    ctx.slash("/notepad later")
    ctx.advance(1)
    ctx.eq(#ctx.said(), before, "too early")
    ctx.advance(1.5)
    ctx.eq(ctx.said()[before + 1], "NotePad: reminder", "reminder line")
end)
```

Run `ct test NotePad`. All tests pass on both clients.

## File rules

- A test file is `tests/test_*.lua` or `tests/*_test.lua`. It must name `ct.test`.
- Start with `local ct = ...`. Each test gets a fresh addon and fresh saved variables.
- `ct.test(name, options, fn)` takes options such as `clients = { "era" }`, `scenario = "id"`, `predicts`, `level`, `server`, `secrets`, `clientState`, `savedVariables`, `perCharacter`, `savedVariablesFile`, `mocks`, `uncachedItems`, `optionalDeps`, `failOnError`, and `checkThat` (`"early"` default, `"late"`, `"missing"`, `"installed"`, or `{ api = n }`).
- `ctx.ns` is the addon's private table. `ctx.client` is `"era"` or `"forever"`. `ctx.level` is the offline level.

## Calls you need most

| Player action or result | Call |
| --- | --- |
| Game event | `ctx.fire("BAG_UPDATE", 0)` |
| Slash command | `ctx.slash("/notepad")` |
| Click, typing, key, wheel, drag | `ctx.click`, `ctx.type`, `ctx.key`, `ctx.scroll`, `ctx.drag` |
| Cursor, hover, leave, tooltip text | `ctx.moveCursor`, `ctx.hover`, `ctx.leave`, `ctx.tooltipLines` |
| Modifier keys | `ctx.modifier("shift", true)` |
| Time and frames | `ctx.advance(seconds)` |
| Server replies and events (level 11 default) | `ctx.settle()`, `ctx.server.plan`, `ctx.server.act`, `ctx.server.happen`, `ctx.server.orders`, `ctx.server.log` |
| Forever secret widget answers | option `secrets = true` with `ctx.secretAnswers(frame, "IsVisible")` |
| Combat starts, ends | `ctx.combat(true)`, `ctx.combat(false)` |
| Reload, quit, crash, saved text | `ctx.reload()`, `ctx.quit()`, `ctx.crash()`, `ctx.savedText()` |
| Start from a file the game wrote | option `savedVariablesFile = "saved.lua"` (next to the test file) |
| Chat & outbound messages | `ctx.said()`, `ctx.sent()`, `ctx.addonSent()` |
| Character, service state, and mocks | `ctx.character{...}`, `ctx.state{...}`, option `clientState`, `ctx.mock(api, answers)`, `ctx.mockCalls(api)` |
| CheckThat integration | `ctx.run("start"|"end", info)`, `ctx.entry(name, ...)`, `ctx.reports()` |
| UI source, colors, and visual capture | `ctx.uiSourceInstalled(name)`, `ctx.namedTextColors(fs)`, `ctx.itemTextColors(fs)`, optional `ctx.capture(label, bindings)` |
| Clean state and checks | `ctx.assertClean()`, `ctx.eq`, `ctx.same`, `ctx.ok`, `ctx.raises` |

## Things that surprise people

The fake client follows measured client behavior:

- A click flips a `CheckButton` before your scripts run. Do not call `SetChecked` before the click.
- A disabled button runs no script.
- `EditBox:SetText` and `Insert` run `OnTextChanged` on the next frame, if the box is visible. Call `ctx.advance(0.1)`.
- `OnSizeChanged` runs on a size read or on the next frame, not inside `SetWidth`. Call `ctx.advance(0.1)`.
- A timer runs only when `ctx.advance` moves the clock.
- Chat can already hold lines from the client at login. Count `#ctx.said()` before the action and read the new lines.
- A new frame reports nothing you did not cause. Advance one frame after you show a window if a later check counts events.

## Prove that a test can fail

A test that never failed proves nothing. For each behavior:

1. Copy the addon folder to a scratch folder.
2. Break the one line that does the behavior in the copy.
3. Run `ct test <copy>`. It must exit 1, and the failed check must name that behavior.
4. Delete the copy.

Do not edit the real addon to do this.

## Read the confidence output

`ct test NotePad --confidence` prints one line for each client:

- `HIGH`: no listed simulation problem. An empty test also gets this. It does not prove your behavior ran.
- `PARTIAL` or `LOW`: read the named items under the line (`unmodeled stubs`, `typed defaults`, `guessed keys`, `nil reads`). Give the data with `ctx.character`, `ctx.state` or `ctx.mock`, or say that the result rests on an assumption.

**What this result covers** gives a level for each type of claim: logic, layout, drawing, event order and server answers. `not checked` means that no test touched that type. An overall HIGH says nothing about it. Drawing, event order and server answers never reach HIGH offline. See `docs/coverage.md`.

Exit code 0 means pass, 1 means a test failed or a file did not load, 2 means the run could not start.

To require that named checks ran, add `tests/scenarios.json` and use `--require-scenarios` (see `docs/addon-tests.md`).

If a test file is slow or waits on slots, run `ct test --timing` or `ct slots`; each test times out after 300 seconds by default (`CT_TEST_TIMEOUT` changes it; see `docs/addon-tests.md`).

## Hand over to the game

Offline tests cannot prove:

- how a screen looks (use `ct test --render`, then a player);
- real server answers, timing, other players, sound, feel;
- any API behavior that the confidence output names as assumed.

List these items and use the `ct-test-plan` skill to write in-game steps for them.
