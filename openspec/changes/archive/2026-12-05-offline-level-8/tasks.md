## 1. Widgets (#367)

- [x] 1.1 `tools/widget_returns.lua` and `tools/clients/widget-returns.json` (Era and Forever).
- [x] 1.2 Harness: typed members, shared metatable, unknown keys nil, `GetChildren`/`GetRegions`, protected anchoring.

## 2. Dependencies and TOC (#368)

- [x] 2.1 `H.tocLine`, `H.tocDeps`, `H.pickToc`, `H.tocFiles` options (client, root, warnings, xml).
- [x] 2.2 Runner: `loadDeps`, dependencies before the addon with their `ADDON_LOADED`, `C_AddOns` lists them.

## 3. Defaults (#370, #361) and helpers (#371)

- [x] 3.1 `tests/fake_defaults.lua`, `tests/fake_encoding.lua`, `tests/fake_blizzard.lua` (with `tests/test_fake_blizzard.lua`), `H.level8`.
- [x] 3.2 `ctx.addonSent`; `ct.test` option `level`; `ct.API` 2.

## 4. Templates and XML (#374)

- [x] 4.1 `tests/fake_xml.lua`, `tools/templates_from_source.lua`, `tools/clients/templates.json`.
- [x] 4.2 `H.applyTemplates`, `H.xmlChild`, `H.xmlWidget`, inline handlers, `<Script>` bodies.

## 5. Tests and docs

- [x] 5.1 `tests/test_level8.lua` with fixtures in `tests/fixtures/Level8`; break checks for widgets, XML, defaults and dependencies.
- [x] 5.2 Docs: offline-and-recordings, addon-tests, authoring-plans, tools-guide, troubleshooting, contracts, agent-integration (offline 8, ctx 2), the plan skill, HelloCT.
- [x] 5.3 Follow-up issue for the gaps the survey still shows.
