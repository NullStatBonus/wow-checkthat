"""Compare level 9 with and without Blizzard's UI code and keep docs/level-9-gaps.md current (#1129).

  .venv/bin/python tools/level_gaps.py          fail when the page is out of date
  .venv/bin/python tools/level_gaps.py --write  refresh the page after you check the change

Needs both pinned sources (tools/ui_source.py --prepare era|forever). make ui-source runs the check.
"""
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import subprocess

import coverage as cov
import ct
from window_inventory import discover
from window_report import HOSTS

ROOT = Path(__file__).resolve().parents[1]
PAGE = ROOT / "docs/level-9-gaps.md"
NEEDS = ROOT / "tools/clients/level10-needs.json"  # the same differences for the level 9 reports (tests/fake_level10.lua)
FAMILIES = 2  # names that at least this many addon families use
ANSWERED = ("modeled", "measured")
STOCK = "Blizzard UI Lua"  # the inventory's name for Blizzard's code
SOURCE = "blizzard-ui"  # the fake client's name for it
WINDOW = "window "  # scenarios of whole windows

# What an addon author sees without Blizzard's code. A new difference needs a sentence here and a gone one loses it.
NO_CHECK = "The pool has no `DoesObjectBelongToPool`."
DIFFERENCES = {
    "CreateFramePool": NO_CHECK,
    "CreateObjectPool": NO_CHECK,
    "CreateScrollBoxListLinearView": "Every row exists, also the ones out of view. Rows have no place on the screen and do not scroll. A change of the data builds new rows. The view has no `FindFrame`.",
    "CreateTexturePool": NO_CHECK,
    "CreateUnsecuredObjectPool": NO_CHECK,
    "CreateUnsecuredRegionPoolInstance": NO_CHECK,
    "FindInTableIf": "With no match it returns no value. The game returns nil.",
    "GetBindingName": "It returns no value. The game returns the display name, or the binding itself when it has none.",
    "NineSliceUtil.ApplyLayoutByName": "An unknown layout name makes empty pieces. The game's code makes none and raises an error.",
    "ScrollFrame_OnLoad": "The new scroll bar has no anchor points. It stays shown when there is nothing to scroll, and it reports nothing to scroll for a long child.",
    "ScrollUtil.AddAcquiredFrameCallback": "After a change of the data, the callback runs again for every row. On Forever, `iterateExisting` also does not call back for the rows that exist.",
    "ScrollingEdit_OnTextChanged": "The scroll frame jumps to the cursor in one `SetVerticalScroll` call. The game moves there in steps of half a page.",
    "ScrollingEdit_OnUpdate": "The scroll frame jumps to the cursor in one `SetVerticalScroll` call. The game moves there in steps of half a page.",
    "TaxiNodeOnButtonEnter": "The flight cost line draws the coins with `|T` texture markup. The game uses `|A` atlas markup.",
    "GameTooltip_SetDefaultAnchor": "The tooltip gets no anchor point.",
    "GetDifficultyColor": "It returns no colors for any difficulty.",
    "GetValueOrCallFunction": "It returns nil and never calls the function.",
    "IsSecureCmd": "It returns nothing, also for a secure command such as `/cast`.",
    "RaidWarningUtil.AddMessage": "`RaidWarningFrame:AddMessage` gets 3 values. The game passes 4, and the last one can be nil.",
    "ScrollUtil.AddManagedScrollBarVisibilityBehavior": "The scroll bar never hides, and the list keeps its old anchors.",
    "ScrollUtil.InitScrollBoxListWithScrollBar": "The scroll bar does not follow the list, and it reports nothing to scroll.",
    "RaidNotice_AddMessage": "On Forever, `RaidWarningFrame:AddMessage` gets 3 values. The game passes 4, and the last one can be nil.",
    "SecondsToTime": "The text holds the finished word, such as `1 Sec`. The game returns `1 |4Sec:Sec;` and picks the word when it draws the text.",
    "SetClampedTextureRotation": "The texture keeps its coordinates and size at every angle. The game also swaps width and height at 90 and 270 degrees.",
    "UnitFrame_OnEnter": "The unit tooltip gets no anchor point.",
    "window GameMenuFrame": "The menu opens 1 pixel high, and its buttons have no place on the screen.",
    "window SettingsPanel": "Closing the settings does not open the game menu.",
}


def families(usage, category, name):
    """How many addon families use a name, or None when the survey does not count it."""
    return usage.get(category if category in cov.CALLS else "tableCalls", {}).get(name, [None])[0]


def queue(usage, before, after):
    """Names where Blizzard's code replaces our answer: {name: families} for the used ones, and how many the survey does not count."""
    out, uncounted = {}, 0
    for (category, name), (cls, source) in before.items():
        if cls not in ANSWERED or source == STOCK or after[category, name][1] != STOCK:
            continue
        count = families(usage, category, name)
        uncounted += count is None
        if (count or 0) >= FAMILIES:
            out[name] = count
    if not out:
        raise ValueError("no copied function found: check the provider names of tools/coverage_probe.lua")
    return out, uncounted


def readings(client, checkout, env=None):
    """Run every scenario once: name -> (state, provider, reading)."""
    env = dict(os.environ, **(env or {}), **{"CT_UI_SOURCE_" + client.upper(): str(checkout)})
    result = subprocess.check_output(["luajit", "tools/level_gaps.lua", client], cwd=ROOT, env=env, text=True, timeout=300)
    return {name: tuple(rest) for name, *rest in (line.split("\t", 3) for line in result.splitlines())}


def differences(client, copies, others, before, after):
    """The names whose readings differ, each with a mark of both readings. copies: our answers that Blizzard's code replaces. others:
    more names with a scenario. Raise when a reading is missing, failed, proves nothing or came from the wrong provider."""
    changed, bad = {}, []
    for name in sorted(set(copies) | set(others)):
        pair, weak = [], False
        for label, run, blizzard in (("without", before, False), ("with", after, True)):
            state, provider, value = run.get(name, ("missing", "-", "no scenario in tools/level_gaps.lua"))
            pair.append(value)
            weak = weak or state == "weak"
            # A copy that does nothing is weak without the code. With the code, a weak scenario proves nothing.
            if state not in (("ok",) if blizzard else ("ok", "weak")):
                bad.append(f"{name} {label} Blizzard's code: {state}: {value}")
            elif name in copies and (provider == "-" or (provider == SOURCE) != blizzard):
                bad.append(f"{name} {label} Blizzard's code: answered by {provider}")
        if pair[0] != pair[1]:
            changed[name] = hashlib.sha256("\0".join(pair).encode()).hexdigest()[:8]
        elif weak:
            bad.append(f"{name}: the same reading both ways, but an empty function gives it too")
    if bad:
        raise ValueError(f"{client}: {len(bad)} bad readings\n  " + "\n  ".join(bad))
    return changed


def collect(pins):
    corpus = json.loads((ROOT / "tools/clients/usage.json").read_text())["usage"]

    def inspect(client):
        checkout = os.environ["CT_UI_SOURCE_" + client.upper()]
        surface = json.loads((ROOT / "tools/clients" / (client + ".json")).read_text())
        names = sorted(cov.inventory_names(surface))
        probe = lambda path: cov.probe(client, names, env=dict(os.environ, **{"CT_UI_SOURCE_" + client.upper(): str(path)}))
        before, after = probe(""), probe(checkout)
        usage = corpus[client]
        used, uncounted = queue(usage, before, after)
        rows = {r["name"]: r for r in discover(client, Path(checkout))}
        ours, stock = readings(client, ""), readings(client, checkout)
        # A copy can also change because Blizzard's code runs below it, so compare every used name that has a scenario.
        others = {name for name in stock if name.startswith(WINDOW)
                  or any((families(usage, category, name) or 0) >= FAMILIES for category in ("api", "tableMethods"))}
        gained = [key for key in names if before[key][0] not in ANSWERED and after[key][0] in ANSWERED]
        return dict(build=surface["build"], pin=pins[client], used=used, uncounted=uncounted,
                    changed=differences(client, used, others, ours, stock), gained=Counter(category for category, _ in gained),
                    known=sorted(name for category, name in gained if families(usage, category, name)),
                    owners=Counter(name.split(".")[0] for category, name in gained if category == "tableMethods"),
                    hosts=sorted(HOSTS.keys() & rows.keys()))

    return ct.by_client(pins, inspect)


def render(data):
    changed = {name for r in data.values() for name in r["changed"]}
    if changed != set(DIFFERENCES):
        raise ValueError("Explain in DIFFERENCES: %s. Remove from it: %s." % (
            ", ".join(sorted(changed - set(DIFFERENCES))) or "nothing", ", ".join(sorted(set(DIFFERENCES) - changed)) or "nothing"))
    known = sorted({name for r in data.values() for name in r["known"]})
    label = {"era": "Era", "forever": "Forever"}
    lines = ["# CheckThat — What level 9 cannot test", "",
             "![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)", "",
             "**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**", "",
             "---", "",
             "Level 9 runs with or without [Blizzard's own UI code](offline-and-recordings.md). This page lists what changes when that code is missing. `tools/level_gaps.py` writes it from a run of both ways.", "",
             "Read with: " + ", ".join(f"{label[c]} {r['build']}" for c, r in data.items()) + ".", "",
             "## Behavior that differs", "",
             f"Our copies of these functions answer, but not as the game does. We compared the copied functions that the addon survey counts for {FAMILIES} or more addon families. It does not count " + " and ".join(f"{r['uncounted']:,} copied table methods on {label[c]}" for c, r in data.items()) + ", so those are not compared.", "",
             "| Function or window | Client | Without Blizzard's code |", "|---|---|---|"]
    for name in sorted(changed):
        clients = ", ".join(label[c] for c, r in data.items() if name in r["changed"])
        lines.append(f"| `{name.replace(WINDOW, '')}` | {clients} | {DIFFERENCES[name].replace('|', chr(92) + '|')} |")
    # A changed reading changes its mark, so nobody can miss that a sentence above needs another look.
    lines += ["", "<!-- readings: " + "; ".join(f"{c} " + ", ".join(f"{n} {m}" for n, m in sorted(r["changed"].items())) for c, r in data.items()) + " -->"]
    lines += ["", "## Behavior that matches", "",
              "One scenario for each function gave the same result both ways, and another result with the function emptied out. Other inputs can still differ.", ""]
    for client, r in data.items():
        same = sorted(set(r["used"]) - r["changed"].keys())
        lines += [f"**{label[client]}, {len(same)} of {len(r['used'])}:** " + ", ".join(f"`{n}`" for n in same), ""]
    lines += ["## Functions with no real answer", "",
              "Without Blizzard's code these return nothing or a default value. " + ("The addon survey found use of " + ", ".join(f"`{n}`" for n in known) + "." if known else "The addon survey found no use of them, but it does not count most table methods. Check the ones your addon calls."), "",
              "| Client | Global functions | `C_` functions | Table methods | Tables with the most |", "|---|---|---|---|---|"]
    for client, r in data.items():
        top = sorted(r["owners"].items(), key=lambda kv: (-kv[1], kv[0]))[:12]
        lines.append(f"| {label[client]} | {r['gained']['api']:,} | {r['gained']['cApi']:,} | {r['gained']['tableMethods']:,} | " + ", ".join(f"`{n}` {v}" for n, v in top) + " |")
    lines += ["", "## Windows", "",
              "These real windows have tests only with Blizzard's code: " + ", ".join(f"`{n}`" for n in sorted({n for r in data.values() for n in r["hosts"]})) + ".", ""]
    lines += ["Most other window frames exist after login either way, so a frame that exists proves nothing about its controls. For the evidence on each window, open the [window inventory](stock-windows.html).", "",
              "## What Blizzard's code does not add", "",
              "Server answers, artwork and combat limits still need the game. See [the support rubric](support-rubric.md)."]
    return "\n".join(lines) + "\n"


def verify(pins, *, write=False):
    data = collect(pins)
    page = render(data)
    for client, r in data.items():
        print(f"{client}: {len(r['used'])} copied functions and the windows compared, {len(r['changed'])} differ: {', '.join(r['changed'])}")
    needs = json.dumps({client: {name: DIFFERENCES[name] for name in sorted(r["changed"])} for client, r in data.items()}, indent=1) + "\n"
    if write:
        PAGE.write_text(page, encoding="utf-8")
        NEEDS.write_text(needs, encoding="utf-8")
    elif any(not path.exists() or path.read_text(encoding="utf-8") != text for path, text in ((PAGE, page), (NEEDS, needs))):
        raise ValueError("docs/level-9-gaps.md or tools/clients/level10-needs.json is out of date. Check the change, then run python tools/level_gaps.py --write.")


if __name__ == "__main__":
    import argparse
    import ui_source
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--write", action="store_true", help="refresh the page after you check the change")
    args = parser.parse_args()
    cov.load_env()
    verify(ui_source.verified_pins(), write=args.write)
