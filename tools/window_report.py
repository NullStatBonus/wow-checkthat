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
STATUSES = {"Stock host", "Stock tab", "Dialog model", "Partial", "Supplied host", "Restricted", "Unknown",
            "Unavailable", "Off track"}
COMMON = {
    "BankFrame": ("ctx.state({bank={open=true}})", "Opening the bank does not produce a visible stock window."),
    "QuestFrame": ("ctx.character({questgiver={available=…}})", "An offer does not display the quest frame."),
    "GossipFrame": ("ctx.character({gossip={text=…, options={}}})", "The snapshot does not show the stock UIThemeContainerFrame root."),
    "AddonCompartmentFrame": ("AddonCompartmentFrame:RegisterAddon(info) or AddonCompartmentFunc in the TOC, then a click",
                              "tests/test_level9_compartment.lua checks the count and the entry callbacks. The place at the minimap and the artwork have no proof."),
    "ContainerFrame1": ("ToggleBackpack()", "Bag data is simulated. Stock button layout has no proof."),
    "CharacterFrame": ("ToggleCharacter(\"PaperDollFrame\")", "A visible placeholder has zero bounds."),
    "SettingsPanel": ("Settings.OpenToCategory(id)", "tests/test_level9_settingspanel.lua checks opening by ID, the category list, the rows, a changed value, the tabs, close and reopen. The artwork, the search box and gamepad focus have no proof. Without Blizzard's UI code, Close does not open the game menu."),
    "GameTooltip": ("GameTooltip:SetOwner(frame, anchor), a Set method and Show()", "tests/test_level10_tooltip.lua checks the owner, the anchor type, the lines, a comparison, a status bar, hide and reuse. The size, the place beside the owner and the health bar of a unit have no proof (#1133)."),
    "WorldMapFrame": ("ToggleWorldMap()", "tests/test_level10_windows.lua checks opening, a changed map, the parent map, the canvas and closing with Blizzard's code. The place of the panel, the pins and the art have no proof."),
    "UIErrorsFrame": ("UI_ERROR_MESSAGE, UI_INFO_MESSAGE or UIErrorsFrame:AddExternalErrorMessage(text)", "tests/test_level10_windows.lua checks the text, the colors and an event that an addon takes away. The fade and the place of the lines have no proof."),
    "SpellBookFrame": ("ToggleSpellBook(\"spell\")", "tests/test_level10_windows.lua checks opening, a school tab, the first button and closing on Era. The artwork and the cooldowns have no proof. Forever has no such window."),
    "EditModeManagerFrame": ("ShowUIPanel(EditModeManagerFrame)", "tests/test_level10_windows.lua checks entering, a selected and moved frame, taking the move back and leaving. Saving a layout and the grid have no proof."),
    "PlayerFrame": ("ctx.character({player={…}}) or ctx.combat(true)", "tests/test_level10_windows.lua checks health, power, level and combat. The artwork, the rest state and vehicles have no proof."),
    "ChatFrame1": ("print(text), a CHAT_MSG event or ChatFrame_OpenChat(text)", "tests/test_level10_windows.lua checks printing, a filter, the tabs, the edit box and sending. Wrapped lines, scrolling and the fade have no proof."),
    "PlayerCastingBarFrame": ("ctx.character({casting={player={…}}})", "tests/test_level10_windows.lua checks a cast, a delay, its end, an interrupt and a channel. The artwork and the time of the fade have no proof."),
    "FriendsFrame": ("ToggleFriendsFrame()", "The simulated frame opens with zero bounds."),
    "LFGParentFrame": ("LFGParentFrame:Show()", "Direct display of the placeholder has zero bounds."),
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


def common_test(name):
    """The test file that a reviewed row names, and its offline level."""
    found = re.match(r"(tests/test_level(\d+)_\w+\.lua) ", COMMON[name][1]) if name in COMMON else None
    return found.groups() if found else ("", "")


def classify(row, observation):
    """Return disposition, tested behavior and the remaining limit."""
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


def evidence(client, rows, observed, uses, census):
    result = []
    for row in rows:
        name = row["name"]
        catalog, kind, _, after = observed[name]
        status, verified, limit = classify(row, observed[name])
        family = family_of(row)
        trigger = ""
        test = ""
        if status in ("Stock host", "Stock tab"):
            host = HOSTS[name if status == "Stock host" else row["parent"]]
            trigger, test = host[2], f"tests/test_level9_{host[0]}.lua"
        elif status == "Supplied host":
            trigger, test = "OpenProfessionUIToSkillLine / ShowProfessionsCustomerOrdersFrame", "tests/test_level9_uisource.lua"
        elif name.startswith("StaticPopupDialogs."):
            trigger = 'StaticPopup_Show("' + name.split(".", 1)[1] + '", …)'
            test = "tools/window_probe.lua"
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


def collect(pins):
    corpus = json.loads((ROOT / "tools/clients/usage.json").read_text())
    env = dict(os.environ, CT_UI_SOURCE_ALLOW_TESTS="1")

    def inspect(client):
        checkout = Path(env["CT_UI_SOURCE_" + client.upper()])
        data = json.loads((ROOT / "tools/clients" / (client + ".json")).read_text())
        rows = discover(client, checkout)
        exercise(client, rows, env)
        observed = startup(client, checkout, data["interface"], rows)
        return dict(build=data["build"], pin=pins[client], families=corpus["families"][client],
                    rows=evidence(client, rows, observed, corpus["usage"][client]["frames"], data["frames"]))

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


def verify(pins, *, write=False):
    data = collect(pins)
    page = render(data)
    for client, result in data.items():
        counts = Counter(r["status"] for r in result["rows"])
        print(f"{client}: {len(result['rows'])} window candidates, {dict(sorted(counts.items()))}")
    if write:
        REPORT.write_text(page, encoding="utf-8")
    elif not REPORT.exists() or REPORT.read_text(encoding="utf-8") != page:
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
    parser.add_argument("--write", action="store_true", help="refresh the reviewed report after checking source changes")
    args = parser.parse_args()
    ui_source.cov.load_env()
    verify(ui_source.verified_pins(), write=args.write)
