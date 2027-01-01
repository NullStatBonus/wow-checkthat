"""Build the offline, searchable window evidence report for verified Blizzard pins."""
from collections import Counter
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

import ct
from window_inventory import discover

ROOT = Path(__file__).resolve().parents[1]
REPORT = ROOT / "docs/stock-windows.html"
SUMMARY = ROOT / "docs/stock-windows.md"


def startup(client, checkout, interface, rows):
    """Observe the real level 9 catalogue and globals without calling any open functions."""
    with tempfile.TemporaryDirectory() as tmp:
        toc = Path(tmp) / "Probe.toc"
        toc.write_text(f"## Interface: {interface}\n")
        names = Path(tmp) / "names"
        names.write_text("".join(f"{r['name']}\t{r['addon']}\n" for r in rows), encoding="utf-8")
        result = subprocess.check_output(["luajit", "tools/window_probe.lua", str(toc), str(names)],
                                         cwd=ROOT, env=dict(os.environ, **{"CT_UI_SOURCE_" + client.upper(): str(checkout)}),
                                         text=True, timeout=120)
    observed = {}
    for line in result.splitlines():
        name, catalog, kind, dialog, after = line.split("\t")
        if name in observed:
            raise ValueError(f"{client}: duplicate window observation {name}")
        observed[name] = catalog, kind, dialog, after
    if len(observed) != len(rows) or set(observed) != {r["name"] for r in rows}:
        raise ValueError(f"{client}: incomplete or duplicate window observations")
    return observed

# Evidence is deliberately scoped to the tested interaction. Discovery alone
# cannot promote a name, including a table with the expected child keys.
HOSTS = {
    "MailFrame": ("stock_windows", "pinned mail", "ctx.character({mail={open=true, draft={price=30}, {sender=…, subject=…}}})",
                  "Inbox subjects, sender, Send Mail and Inbox tabs, close, reopen and reload.",
                  "Postage is supplied. No delivery or server response is tested."),
    "MerchantFrame": ("stock_windows", "pinned merchant", "ctx.character({merchant={items=…}})",
                      "Stock display, purchase from a fixture, inventory, balance, buyback tab and refresh.",
                      "No transaction reaches a service. Supply item details and advance a frame for updates."),
    "ColorPickerFrame": ("stock_editors", "pinned stock color picker", "ColorPickerFrame:SetupColorPickerAndShow(info)",
                         "Resize for opacity, cancel to restore, reopen and accept with stock buttons.",
                         "A programmatic RGB change does not establish native swatch or HSV callback behavior."),
    "AuctionFrame": ("auction_hosts", "pinned auction host", "ctx.state({auctions={open=true}})",
                     "Stock tabs, labels, geometry, session events, close, reopen and reload.",
                     "Live prices, sale timing and cancellation are outside this check."),
    "ClassTrainerFrame": ("stock_windows", "pinned trainer", "ctx.character({trainer={services=…}}) then OpenTrainer()",
                          "Train once, charge once, refresh the service, close, reopen and reload.",
                          "The service list and price come from the fixture."),
    "MacroFrame": ("stock_editors", "pinned stock macro", "MacroFrame_LoadUI() and ShowUIPanel(MacroFrame)",
                   "Edit, save on close and reopen without a duplicate edit.",
                   "Only the simulated macro store changes. Macro execution is outside scope."),
}
HOSTS["AuctionHouseFrame"] = HOSTS["AuctionFrame"]
TABS = {"AuctionFrameTab1", "AuctionFrameTab2", "AuctionFrameTab3", "AuctionHouseFrame.BuyTab",
        "AuctionHouseFrame.SellTab", "AuctionHouseFrame.AuctionsTab", "MailFrameTab1", "MailFrameTab2",
        "MerchantFrameTab1", "MerchantFrameTab2"}
# What the level 10 window checks do not show, for a window without a review of its own.
CHECKED_LIMIT = "The artwork, the place on the screen and the answers of a live server have no proof."
STATUSES = {"Stock host", "Stock tab", "Checked window", "Dialog model", "Partial", "Supplied host", "Restricted", "Unknown",
            "Unavailable", "Off track"}
COMMON = {
    "BankFrame": ("ctx.state({bank={open=true, [0]={canView=true, tabs={}}}})", CHECKED_LIMIT),
    "QuestFrame": ("ctx.character({questgiver={available=…}})", CHECKED_LIMIT),
    "GossipFrame": ("ctx.character({gossip={text=…, options={}}})", CHECKED_LIMIT),
    "AddonCompartmentFrame": ("AddonCompartmentFrame:RegisterAddon(info) or AddonCompartmentFunc in the TOC, then a click",
                              "tests/test_level9_compartment.lua checks the count and the entry callbacks. The place at the minimap and the artwork have no proof."),
    "ContainerFrame1": ("ToggleBackpack()", CHECKED_LIMIT),
    "CharacterFrame": ("ToggleCharacter(\"PaperDollFrame\")", CHECKED_LIMIT),
    "SettingsPanel": ("Settings.OpenToCategory(id)", "tests/test_level9_settingspanel.lua checks opening by ID, the category list, the rows, a changed value, the tabs, close and reopen. The artwork, the search box and gamepad focus have no proof. Without Blizzard's UI code, Close does not open the game menu."),
    "GameTooltip": ("GameTooltip:SetOwner(frame, anchor), a Set method and Show()", "tests/test_level10_tooltip.lua checks the owner, the anchor type, the lines, a comparison, a status bar, hide and reuse. The size, the place beside the owner and the health bar of a unit have no proof (#1133)."),
    "WorldMapFrame": ("ToggleWorldMap()", "tests/test_level10_windows.lua checks opening, a changed map, the parent map, the canvas and closing with Blizzard's code. The place of the panel, the pins and the art have no proof."),
    "UIErrorsFrame": ("UI_ERROR_MESSAGE, UI_INFO_MESSAGE or UIErrorsFrame:AddExternalErrorMessage(text)", "tests/test_level10_windows.lua checks the text, the colors and an event that an addon takes away. The fade and the place of the lines have no proof."),
    "SpellBookFrame": ("ToggleSpellBook(\"spell\")", "tests/test_level10_windows.lua checks opening, a school tab, the first button and closing on Era. The artwork and the cooldowns have no proof. Forever has no such window."),
    "EditModeManagerFrame": ("ShowUIPanel(EditModeManagerFrame)", "tests/test_level10_windows.lua checks entering, a selected and moved frame, taking the move back and leaving. Saving a layout and the grid have no proof."),
    "PlayerFrame": ("ctx.character({player={…}}) or ctx.combat(true)", "tests/test_level10_windows.lua checks health, power, level and combat. The artwork, the rest state and vehicles have no proof."),
    "ChatFrame1": ("print(text), a CHAT_MSG event or ChatFrame_OpenChat(text)", "tests/test_level10_windows.lua checks printing, a filter, the tabs, the edit box and sending. Wrapped lines, scrolling and the fade have no proof."),
    "PlayerCastingBarFrame": ("ctx.character({casting={player={…}}})", "tests/test_level10_windows.lua checks a cast, a delay, its end, an interrupt and a channel. The artwork and the time of the fade have no proof."),
    "FriendsFrame": ("ToggleFriendsFrame()", CHECKED_LIMIT),
    "LFGParentFrame": ("ShowLFGParentFrame() on Forever, LFGVanilla_ShowFrame() on Era", CHECKED_LIMIT),
    "TradeSkillFrame": ("ctx.character({tradeskill={open=true,recipes={}}})", "Skill data does not establish stock recipe controls."),
    "ProfessionsBookFrame": ("ctx.character({tradeskill={open=true,recipes={}}})", "A trade skill snapshot does not open the recipe book."),
}
DIALOGS = {
    "context": "Needs the matching item, money or input fixture.",
    "dynamic": "The first tick or spell context supplies the text.",
    "handler": "Lifecycle handlers need a dedicated scenario.",
    "labels": "The stock definition needs text or a primary button.",
    "registry": "No matching installed Blizzard callback was verified.",
    "format": "Needs custom formatting arguments.",
}


WINDOW_CHECKS = "tests/test_level10_window_checks.lua"


def window_checks():
    """The rows that WINDOW_CHECKS runs: client -> name -> how it opens, its count of named controls, its written limit,
    whether a recorded model stands in for Blizzard's XML and whether M.open has an opener for it."""
    script = """local checks = dofile("tests/window_checks.lua")
    for _, client in ipairs({ "era", "forever" }) do for _, row in ipairs(checks.rows(client)) do
        print(table.concat({ client, row.name, row.how, #row.controls, row.limit or "", row.model and "model" or "", checks.open[row.name] and "way" or "", row.stays and "stays" or "" }, "\t")) end end"""
    out = subprocess.check_output(["luajit", "-e", script], cwd=ROOT, text=True, timeout=60)
    rows = {"era": {}, "forever": {}}
    for line in out.splitlines():
        client, name, how, controls, limit, model, way, stays = line.split("\t")
        rows[client][name] = dict(how=how, controls=int(controls), limit=limit, model=bool(model), way=bool(way), stays=bool(stays))
    return rows


def check_trigger(name, check):
    # A reviewed trigger counts only where a test runs it: its own test, or the opener of the window checks.
    if name in COMMON and (common_test(name)[0] or check["how"] == "way"):
        return COMMON[name][0]
    return {"login": "On the screen after the login", "panel": f"ShowUIPanel({name})", "show": f"{name}:Show()",
            "way": "M.open in tests/window_checks.lua"}[check["how"]]


def common_test(name):
    """The test file that a reviewed row names, and its offline level."""
    found = re.match(r"(tests/test_level(\d+)_\w+\.lua) ", COMMON[name][1]) if name in COMMON else None
    return found.groups() if found else ("", "")


def classify(row, observation, check=None):
    """Return disposition, tested behavior and the remaining limit. check: the row of window_checks for this window."""
    name, load = row["name"], row["load"]
    catalog, kind, dialog, after = observation
    if load == "unavailable":
        return "Off track", "", "No selected TOC path to this definition. Check again when the pin changes."
    if catalog == "WRONG_GAME_TYPE":
        return "Unavailable", "", "The load catalogue rejects this addon for this client."
    if catalog in ("DISABLED", "BANNED", "INSECURE", "INTERFACE_VERSION"):
        return "Restricted", "", f"The simulated loader reports {catalog}. Recheck under a matching game policy."
    if row.get("basis") == "registration-only":
        return "Unknown", "", "Panel registration found. A concrete root declaration is still missing."
    if name in HOSTS:
        return "Stock host", *HOSTS[name][3:]
    if name in TABS and row["parent"] in HOSTS:
        if row["parent"] in ("MailFrame", "MerchantFrame"):
            return "Stock tab", "Stock tab selection and return.", "Server behavior and native artwork are outside this check."
        return "Stock tab", "Label and bounds on the real auction window.", "Tab content and live transactions need separate tests."
    if check and check["limit"]:
        proof = "Stays closed at level 10 after the action that opens it elsewhere." if check["way"] else ""
        return "Partial", proof, f"No check opens it: {check['limit']}."
    if check:
        count = check["controls"]
        controls = f" with {count} named control{'s' if count > 1 else ''}" if count else ""
        opened = ("Stays on the screen. Its content shows and hides twice at level 10." if check["stays"]
                  else f"Opens{controls}, closes and opens again at level 10.")
        bare = "" if count or check["stays"] else "No control of it has a check. "
        if check["model"]:
            return ("Partial", opened, f"A recorded model stands in for Blizzard's XML (#1184). {bare}{CHECKED_LIMIT}")
        level = common_test(name)[1]
        flow = f"Tested flow at level {level}. " if level else ""
        return "Checked window", flow + opened, COMMON[name][1] if level else bare + CHECKED_LIMIT
    if dialog.startswith("reopened"):
        return ("Dialog model", f"Stock callback registered. Simulated text, buttons, hide and reopen with {dialog[-1]} arguments.",
                "No button action, native geometry or server response was tested.")
    if dialog in DIALOGS:
        return "Partial", "Dialog registry entry.", DIALOGS[dialog]
    if name in ("ProfessionsFrame", "ProfessionsCustomerOrdersFrame"):
        return "Supplied host", "Stock bootstrap dispatch to a supplied test host.", "No stock crafting page or order list verified."
    if name in COMMON:
        level = common_test(name)[1]
        proof = [f"Tested flow at level {level}."] if level else []
        if after != "-":
            proof.append("After the trigger at level 9 · " + after if level else "After the trigger · " + after)
        return "Partial", " ".join(proof) or "Fixture only.", COMMON[name][1]
    if kind != "nil":
        return "Unknown", f"Startup global of type {kind}.", "Needs a stock owner, a working trigger and a control check."
    if load == "lod":
        return "Unknown", "", "No host at startup. Exercise the demand load and verify construction before attaching."
    if row["kind"] == "tab":
        return "Unknown", "", "No startup control. Open its parent and check selection and content."
    return "Unknown", "", "No startup global. Verify the creation trigger and client conditions."


# These are work queues, independent of the support classification.
FAMILIES = {
    "Dialogs": r"StaticPopup|Dialog|Popup",
    "Trade and storage": r"Auction|Bank|Container|Backpack|Bag|Mail|Merchant|Trade|Craft|Profess|Trainer|Recipe|Socket|Loot|Transmog|Wardrobe|Item",
    "Social and group": r"Chat|Guild|Friend|Communit|Group|Invite|Party|Raid|Arena|PVP|Brawl|Battlefield|LFG|LFD|LFR|Roster|Social|Channel|Voice|Club|Calendar",
    "World and quests": r"World|Map|Quest|Gossip|Flight|Garrison|Scenario|Objective|Tracker|POI|Travel|Taxi|Zone|Story|Encounter|Island|Adventure",
    "Character and combat": r"Unit|Player|Target|Character|Combat|Pet|Talent|Spell|Action|Aura|Buff|Debuff|Cast|Health|Totem|Cooldown|Power|Reputation|Inspect|PaperDoll|Rune|Equipment|Achievement|Mount|Collection",
    "Interface": r".",
}
ISSUES = {"Dialogs": 1040, "Trade and storage": 1041, "Social and group": 1042, "World and quests": 1043,
          "Character and combat": 1044, "Interface": 1045}


def family_of(row):
    text = row["addon"] + " " + row["name"]
    return next(key for key, pattern in FAMILIES.items() if re.search(pattern, text, re.I))


def evidence(client, rows, observed, uses, census, checks=None):
    result, checks = [], checks or {}
    for row in rows:
        name = row["name"]
        catalog, kind, _, after = observed[name]
        status, verified, limit = classify(row, observed[name], checks.get(name))
        family = family_of(row)
        trigger = ""
        test = ""
        if status in ("Stock host", "Stock tab"):
            host = HOSTS[name if status == "Stock host" else row["parent"]]
            trigger, test = host[2], f"tests/test_level9_{host[0]}.lua"
        elif status == "Supplied host":
            trigger, test = "OpenProfessionUIToSkillLine / ShowProfessionsCustomerOrdersFrame", "tests/test_level9_uisource.lua"
        elif status == "Checked window":
            trigger, test = check_trigger(name, checks[name]), common_test(name)[0] or WINDOW_CHECKS
        elif name.startswith("StaticPopupDialogs."):
            trigger = 'StaticPopup_Show("' + name.split(".", 1)[1] + '", …)'
            test = "tools/window_probe.lua"
        elif name in checks and status == "Partial":
            test = WINDOW_CHECKS
            if not checks[name]["limit"]:
                trigger = check_trigger(name, checks[name])
        elif name in COMMON and status == "Partial":
            trigger = COMMON[name][0]
            test = common_test(name)[0]
            if after != "-" and not test:
                test = "tools/window_probe.lua"
        elif row.get("load") == "lod":
            trigger = f'C_AddOns.LoadAddOn("{row["addon"]}")'
        if not trigger:
            trigger = ", ".join(row.get("triggers", [])) or "No verified trigger"
        # Aliases can be used by the same family. Never sum overlapping counts.
        names = [name, *row.get("aliases", [])]
        count = max((uses.get(key, [0])[0] for key in names), default=0)
        children = {key: uses[key][0] for key in (*row["controls"], *row.get("control_aliases", {}))
                    if key in uses and uses[key][0]}
        result.append(dict(**row, client=client, catalog=catalog, startup=kind, status=status,
                           proof=verified, missing=limit, trigger=trigger, test=test, family=family,
                           issue=ISSUES[family], uses=count, childUses=children, census=any(key in census for key in names)))
    return result


def exercise(client, rows, env):
    # Do not credit an entire file from one passing case. Run the named
    # interaction for every host, with both pins visible to the test harness.
    active = {row["name"]: row for row in rows if row["load"] != "unavailable" and not row.get("basis")}
    auction = "AuctionFrame" if client == "era" else "AuctionHouseFrame"
    expected = (set(HOSTS) - {"AuctionFrame", "AuctionHouseFrame"}) | {auction}
    missing = expected - active.keys()
    if missing:
        raise ValueError(f"{client}: missing stock windows {sorted(missing)}")
    unexpected = active.keys() & (HOSTS.keys() - expected)
    if unexpected:
        raise ValueError(f"{client}: unexpected active hosts {sorted(unexpected)}")
    for name in expected:
        load = "lod" if name in {auction, "ClassTrainerFrame", "MacroFrame"} else "startup"
        if active[name]["load"] != load:
            raise ValueError(f"{client}: review changed load path for {name}")
    for tab in sorted(TABS):
        parent = next((k for k in expected if tab.startswith(k)), None)
        if not parent and tab in active:
            raise ValueError(f"{client}: unexpected active tab {tab}")
        if parent and active.get(tab, {}).get("parent") != parent:
            raise ValueError(f"{client}: missing stock tab {tab} on {parent}")
        if parent and active[tab]["load"] != active[parent]["load"]:
            raise ValueError(f"{client}: review changed load path for {tab}")
    checks = {(HOSTS[k][0], client + " " + HOSTS[k][1]) for k in expected}
    if client == "forever":
        checks.add(("uisource", "Forever profession entry points open the selected skill and customer panel"))
    for module, case in sorted(checks):
        subprocess.run(["luajit", "tests/run.lua", f"tests/test_level9_{module}.lua", case],
                       cwd=ROOT, env=env, check=True)


def exercise_windows(client, env):
    """Run every row of the window checks with the code of this client only: the other client runs its own at the same time."""
    other = "CT_UI_SOURCE_" + ("FOREVER" if client == "era" else "ERA")
    subprocess.run(["luajit", WINDOW_CHECKS], cwd=ROOT, env={k: v for k, v in env.items() if k != other}, check=True)


def collect(pins):
    checks = window_checks()
    corpus = json.loads((ROOT / "tools/clients/usage.json").read_text())
    env = dict(os.environ, CT_UI_SOURCE_ALLOW_TESTS="1")

    def inspect(client):
        checkout = Path(env["CT_UI_SOURCE_" + client.upper()])
        data = json.loads((ROOT / "tools/clients" / (client + ".json")).read_text())
        rows = discover(client, checkout)
        exercise(client, rows, env)
        exercise_windows(client, env)
        observed = startup(client, checkout, data["interface"], rows)
        return dict(build=data["build"], pin=pins[client], families=corpus["families"][client],
                    rows=evidence(client, rows, observed, corpus["usage"][client]["frames"], data["frames"],
                                  checks[client]))

    return ct.by_client(pins, inspect)


def render(data):
    if not data:
        raise ValueError("empty window inventory")
    template = (ROOT / "tools/window_report.html").read_text(encoding="utf-8")
    # One declaration per line makes changed evidence reviewable in a PR.
    lines = []
    for client, result in data.items():
        rows = result["rows"]
        if not rows or len({r["name"] for r in rows}) != len(rows):
            raise ValueError(f"{client}: empty or duplicate inventory")
        for row in rows:
            if (row["client"] != client or row.get("status") not in STATUSES
                    or not all(row.get(k) for k in ("missing", "issue", "source"))):
                raise ValueError(f"{client}: unclassified window {row.get('name')}")
            lines.append(json.dumps(row, separators=(",", ":"), ensure_ascii=False, sort_keys=True))
    meta = {client: {k: v for k, v in result.items() if k != "rows"} for client, result in data.items()}
    return (template.replace("@@BUILDS@@", json.dumps(meta, sort_keys=True).replace("<", "\\u003c"))
            .replace("@@ROWS@@", ",\n".join(lines).replace("<", "\\u003c")))


def load_report(text):
    """Parse builds metadata and per-client window rows from an existing reviewed stock-windows.html."""
    builds_match = re.search(r"const builds=(.*?)\n", text)
    if not builds_match:
        raise ValueError("missing builds metadata in window report")
    builds = json.loads(builds_match.group(1))
    rows_by_client = {client: [] for client in builds}
    for line in text.splitlines():
        if line.startswith('{"addon":'):
            row = json.loads(line.rstrip(","))
            rows_by_client.setdefault(row["client"], []).append(row)
    return {client: {**meta, "rows": rows_by_client.get(client, [])} for client, meta in builds.items()}


def _md_cell(value):
    return str(value).replace("|", "\\|").replace("\n", " ").strip()


def _md_code(value):
    text = str(value).replace("|", "\\|").replace("\n", " ").strip()
    if not text:
        return ""
    fence = "``" if "`" in text else "`"
    return f"{fence}{text}{fence}"


def render_markdown(data):
    """Render a concise GitHub-readable Markdown summary of tested Blizzard windows from reviewed report data."""
    if not data:
        raise ValueError("empty window inventory")
    labels = {"era": "Classic Era", "forever": "WoW Forever"}
    lines = [
        "# CheckThat — Blizzard windows",
        "",
        "![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)",
        "",
        "**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**",
        "",
        "---",
        "",
        "Find a Blizzard frame before you write an addon test. At offline levels 10 and 11, CheckThat loads pinned Blizzard UI code (`ct setup --ui-source`). This summary lists the reviewed stock hosts, tabs, common windows, and checked windows from the pinned builds below.",
        "",
        "For interactive filtering and JSON export across all frames (including dialog models, partial, unknown, and off-track candidates), open `docs/stock-windows.html` locally in a browser from a checkout or unpacked toolkit.",
        "",
        "## Build summary",
        "",
        "| Client | Build | Stock hosts | Stock tabs | Checked windows | Dialog models | Partial | Unknown |",
        "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for client in sorted(data):
        result = data[client]
        counts = Counter(r["status"] for r in result["rows"])
        lines.append(
            f"| {labels.get(client, client)} | `{result['build']}` | {counts['Stock host']} | {counts['Stock tab']} "
            f"| {counts['Checked window']} | {counts['Dialog model']} | {counts['Partial']} | {counts['Unknown']} |"
        )

    lines += [
        "",
        "## Stock hosts and tabs",
        "",
        "These stock windows and their tabs have dedicated interaction scenarios (open, interact, switch tabs, close, reopen, and reload). See [Test against a Blizzard window](visual-setup.md#test-against-a-blizzard-window) for an example.",
        "",
        "| Client | Window / Tab | Kind | Trigger | What ran | Limits |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    for client in sorted(data):
        rows = sorted(
            (r for r in data[client]["rows"] if r["status"] in ("Stock host", "Stock tab")),
            key=lambda r: (0 if r["status"] == "Stock host" else 1, r["name"]),
        )
        for r in rows:
            lines.append(
                f"| {labels.get(client, client)} | {_md_code(r['name'])} | {_md_cell(r['status'])} "
                f"| {_md_code(r['trigger'])} | {_md_cell(r['proof'])} | {_md_cell(r['missing'])} |"
            )

    lines += [
        "",
        "## Common reviewed windows",
        "",
        "Frequently hooked windows with dedicated scenarios or reviewed open/close triggers.",
        "",
        "| Client | Window | Status | Trigger | What ran | Limits |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    for client in sorted(data):
        rows = sorted(
            (r for r in data[client]["rows"] if r["name"] in COMMON and r["status"] not in ("Off track", "Unavailable")),
            key=lambda r: r["name"],
        )
        for r in rows:
            lines.append(
                f"| {labels.get(client, client)} | {_md_code(r['name'])} | {_md_cell(r['status'])} "
                f"| {_md_code(r['trigger'])} | {_md_cell(r['proof'])} | {_md_cell(r['missing'])} |"
            )

    lines += [
        "",
        "## All checked windows",
        "",
        "Windows below open, show their named controls, close, and reopen at level 10/11 with Blizzard's UI code. Artwork, native screen placement, and live server responses still need the game.",
        "",
    ]
    for client in sorted(data):
        rows = sorted(
            (r for r in data[client]["rows"] if r["status"] == "Checked window"),
            key=lambda r: r["name"],
        )
        if not rows:
            continue
        lines += [
            "<details>",
            f"<summary>{labels.get(client, client)} — {len(rows)} checked windows</summary>",
            "",
            "| Window | Addon | Trigger | Named controls |",
            "| --- | --- | --- | ---: |",
        ]
        for r in rows:
            lines.append(
                f"| {_md_code(r['name'])} | {_md_code(r['addon'])} | {_md_code(r['trigger'])} | {len(r.get('controls') or ())} |"
            )
        lines += ["", "</details>", ""]

    lines += [
        "## Full local searchable inventory",
        "",
        "GitHub renders raw HTML files as source text, so this Markdown page covers the reviewed windows and triggers directly. To search all frames, filter by addon family or load path, inspect `Dialog model`, `Partial`, `Unknown`, and `Off track` entries, or export JSON, open `docs/stock-windows.html` locally in a browser from a repository checkout or unpacked toolkit.",
        "",
    ]
    return "\n".join(lines)


def verify(pins, *, write=False):
    data = collect(pins)
    page = render(data)
    summary = render_markdown(data)
    for client, result in data.items():
        counts = Counter(r["status"] for r in result["rows"])
        print(f"{client}: {len(result['rows'])} window candidates, {dict(sorted(counts.items()))}")
    if write:
        REPORT.write_text(page, encoding="utf-8")
        SUMMARY.write_text(summary, encoding="utf-8")
    elif not REPORT.exists() or REPORT.read_text(encoding="utf-8") != page or not SUMMARY.exists() or SUMMARY.read_text(encoding="utf-8") != summary:
        def records(html):
            return {line.rstrip(",") for line in html.splitlines() if line.startswith('{"addon":')}
        old = records(REPORT.read_text(encoding="utf-8")) if REPORT.exists() else set()
        changes = [json.loads(line) for line in old ^ records(page)]
        names = sorted({f"{r['client']} {r['name']}" for r in changes})
        diff = f"{len(names)} changed window records ({', '.join(names[:8])})" if names else "the builds and report template"
        raise ValueError(f"Review {diff}. After checking evidence, run python tools/window_report.py --write.")


if __name__ == "__main__":
    import argparse
    import ui_source
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="refresh the reviewed report and Markdown summary after checking source changes")
    parser.add_argument("--write-md", action="store_true", help="refresh docs/stock-windows.md from the reviewed docs/stock-windows.html without UI source checkouts")
    args = parser.parse_args()
    if args.write_md:
        SUMMARY.write_text(render_markdown(load_report(REPORT.read_text(encoding="utf-8"))), encoding="utf-8")
    else:
        ui_source.cov.load_env()
        verify(ui_source.verified_pins(), write=args.write)
