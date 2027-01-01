# CheckThat — Localization

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

CheckThat keeps every player-facing string in a plain Lua table (`ns.L`) keyed by the whole English sentence. Because `CheckThat/Locales/enUS.lua` sets an `__index` fallback returning the key itself, a missing translation always falls back to English and never raises a Lua error.

## Rules enforced by tests

- **Use the whole English sentence as the key:** write `L["Started %s."]:format(id)`, never `L["Started"] .. " " .. id` and never a variable key `L[key]`. `luajit tests/test_locale.lua` rejects concatenated fragments and variable keys.
- **Keep placeholder order fixed:** CheckThat formats strings with Lua 5.1's `string.format` (`L["..."]:format(a, b)`), not WoW-only positional `%2$s` syntax (which fails in LuaJIT tests). Keep `%s` and `%d` placeholders in the exact same order and count as the English key.
- **Handle plurals with complete sentences:** when singular and plural wording differ, use two complete keys (for example `L["1 step remaining."]` and `L["%d steps remaining."]`) rather than splicing `"s"` onto a word.
- **Keep debug output in English:** `/ct log`, debug lines, and developer reports stay English so bug reports remain searchable across locales.
- **Keep UI labels and help text aligned:** match control names verbatim in help text and follow short, clear plain-language sentences (see `DESIGN.md` and ASD-STE100 guidelines).

## Adding a translation

1. Create `CheckThat/Locales/<locale>.lua` (for example `deDE.lua`, `frFR.lua`, `esES.lua`, `zhCN.lua`, `koKR.lua`, `ruRU.lua`, `ptBR.lua`) using this template:

```lua
-- German (deDE) translations for CheckThat.
if GetLocale() ~= "deDE" then return end

local _, ns = ...
local L = ns.L

L["Start run"] = "Durchlauf starten"
L["Run ended"] = "Durchlauf beendet"
L["Started %s."] = "%s gestartet."
```

2. Add the new file right after `Locales\enUS.lua` in **both** TOC files in the exact same position:
   - `CheckThat/CheckThat_Vanilla.toc`
   - `CheckThat/CheckThat_Camelot.toc`

3. Verify your changes before opening a pull request:

```sh
luajit tests/test_locale.lua
luajit tests/test_smoke.lua
make check
```

`tests/test_locale.lua` checks every `L[...]` call across `CheckThat/`, `tests/test_smoke.lua` loads all TOC files in order, and `make check` verifies that both TOC files match and contain valid Lua 5.1 syntax.
