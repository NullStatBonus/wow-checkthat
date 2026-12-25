"""Compare level 9 with and without Blizzard's UI code and keep docs/level-9-gaps.md current (#1129).

  .venv/bin/python tools/level_gaps.py          fail when the page is out of date
  .venv/bin/python tools/level_gaps.py --write  refresh the page after you check the change

Needs both pinned sources (tools/ui_source.py --prepare era|forever). make ui-source runs the check.
"""
from collections import Counter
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
FAMILIES = 3  # the release bar of tools/coverage.py: names that at least this many addon families use
ANSWERED = ("modeled", "measured")
STOCK = "Blizzard UI Lua"  # the inventory's name for Blizzard's code
SOURCE = "blizzard-ui"  # the fake client's name for it
WINDOW = "window "  # scenarios of whole windows

# What an addon author sees without Blizzard's code. A new difference needs a sentence here and a gone one loses it.
DIFFERENCES = {
    "CreateScrollBoxListLinearView": "Every row exists, also the ones out of view. Rows have no place on the screen and do not scroll. A change of the data builds new rows.",
    "GameTooltip_SetDefaultAnchor": "The tooltip gets no anchor point.",
    "ScrollUtil.AddManagedScrollBarVisibilityBehavior": "The scroll bar never hides, and the list keeps its old anchors.",
    "ScrollUtil.InitScrollBoxListWithScrollBar": "The scroll bar does not follow the list, and it reports nothing to scroll.",
    "SecondsToTime": "The text holds the finished word, such as `1 Sec`. The game returns `1 |4Sec:Sec;` and picks the word when it draws the text.",
    "window GameMenuFrame": "The menu opens 1 pixel high, and its buttons have no place on the screen.",
    "window SettingsPanel": "Closing the settings does not open the game menu.",
    "SetClampedTextureRotation": "The texture keeps its coordinates at every angle.",
}


def queue(usage, before, after):
    """Names that addons use where Blizzard's code replaces a hand-written copy: name -> addon families."""
    out = {}
    for (category, name), (cls, source) in before.items():
        counts = usage.get(category if category in cov.CALLS else "tableCalls", {}).get(name, [0])
        if (cls == "modeled" and source != STOCK and after[category, name] == ("modeled", STOCK)
                and counts[0] >= FAMILIES):
            out[name] = counts[0]
    if not out:
        raise ValueError("no copied function found: check the provider names of tools/coverage_probe.lua")
    return out


def readings(client, checkout, env=None):
    """Run every scenario once: name -> (state, provider, reading)."""
    env = dict(os.environ, **(env or {}), **{"CT_UI_SOURCE_" + client.upper(): str(checkout)})
    result = subprocess.check_output(["luajit", "tools/level_gaps.lua", client], cwd=ROOT, env=env, text=True, timeout=300)
    return {name: tuple(rest) for name, *rest in (line.split("\t", 3) for line in result.splitlines())}


def differences(client, names, before, after):
    """The names whose readings differ. Raise when a reading is missing, failed or came from the wrong provider."""
    changed, bad = [], []
    for name in sorted(set(names) | {n for n in before.keys() | after.keys() if n.startswith(WINDOW)}):
        for label, run, blizzard in (("without", before, False), ("with", after, True)):
            state, provider, value = run.get(name, ("missing", "-", "no scenario in tools/level_gaps.lua"))
            if state != "ok":
                bad.append(f"{name} {label} Blizzard's code: {state}: {value}")
            elif not name.startswith(WINDOW) and (provider == SOURCE) != blizzard:
                bad.append(f"{name} {label} Blizzard's code: answered by {provider}")
        if name in before and name in after and before[name][2] != after[name][2]:
            changed.append(name)
    if bad:
        raise ValueError(f"{client}: {len(bad)} missing readings\n  " + "\n  ".join(bad))
    return changed


def collect(pins):
    corpus = json.loads((ROOT / "tools/clients/usage.json").read_text())["usage"]

    def inspect(client):
        checkout = os.environ["CT_UI_SOURCE_" + client.upper()]
        surface = json.loads((ROOT / "tools/clients" / (client + ".json")).read_text())
        names = sorted(cov.inventory_names(surface))
        probe = lambda path: cov.probe(client, names, env=dict(os.environ, **{"CT_UI_SOURCE_" + client.upper(): str(path)}))
        before, after = probe(""), probe(checkout)
        used = queue(corpus[client], before, after)
        rows = {r["name"]: r for r in discover(client, Path(checkout))}
        ours, stock = readings(client, ""), readings(client, checkout)
        changed = differences(client, used, ours, stock)
        gained = [key for key in names if before[key][0] not in ANSWERED and after[key][0] in ANSWERED]
        return dict(build=surface["build"], pin=pins[client], used=used, changed=changed,
                    gained=Counter("global" if category in cov.CALLS else "table" for category, _ in gained),
                    owners=Counter(name.split(".")[0] for category, name in gained if category not in cov.CALLS),
                    hosts=sorted(HOSTS.keys() & rows.keys()))

    return ct.by_client(pins, inspect)


def render(data):
    changed = {name for r in data.values() for name in r["changed"]}
    if changed != set(DIFFERENCES):
        raise ValueError("Explain in DIFFERENCES: %s. Remove from it: %s." % (
            ", ".join(sorted(changed - set(DIFFERENCES))) or "nothing", ", ".join(sorted(set(DIFFERENCES) - changed)) or "nothing"))
    label = {"era": "Era", "forever": "Forever"}
    lines = ["# CheckThat — What level 9 cannot test", "",
             "![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)", "",
             "**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**", "",
             "---", "",
             "Level 9 runs with or without [Blizzard's own UI code](offline-and-recordings.md). This page lists what changes when that code is missing. `tools/level_gaps.py` writes it from a run of both ways.", "",
             "Read with: " + ", ".join(f"{label[c]} {r['build']}" for c, r in data.items()) + ".", "",
             "## Behavior that differs", "",
             f"Our copies of these functions answer, but not as the game does. We compared every copied function that {FAMILIES} or more addon families use.", "",
             "| Function or window | Client | Without Blizzard's code |", "|---|---|---|"]
    for name in sorted(changed):
        clients = ", ".join(label[c] for c, r in data.items() if name in r["changed"])
        lines.append(f"| `{name.replace(WINDOW, '')}` | {clients} | {DIFFERENCES[name].replace('|', chr(92) + '|')} |")
    lines += ["", "## Behavior that matches", "",
              "One scenario for each function gave the same result both ways. Other inputs can still differ.", ""]
    for client, r in data.items():
        same = sorted(set(r["used"]) - set(r["changed"]))
        lines += [f"**{label[client]}, {len(same)} of {len(r['used'])}:** " + ", ".join(f"`{n}`" for n in same), ""]
    lines += ["## Functions with no real answer", "",
              "Without Blizzard's code these return nothing or a default value. The addon survey found no use of the global ones. It does not count most table methods, so check yours.", "",
              "| Client | Global functions | Table methods | Tables with the most |", "|---|---|---|---|"]
    for client, r in data.items():
        top = sorted(r["owners"].items(), key=lambda kv: (-kv[1], kv[0]))[:12]
        lines.append(f"| {label[client]} | {r['gained']['global']:,} | {r['gained']['table']:,} | " + ", ".join(f"`{n}` {v}" for n, v in top) + " |")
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
    if write:
        PAGE.write_text(page, encoding="utf-8")
    elif not PAGE.exists() or PAGE.read_text(encoding="utf-8") != page:
        raise ValueError("docs/level-9-gaps.md is out of date. Check the change, then run python tools/level_gaps.py --write.")


if __name__ == "__main__":
    import argparse
    import ui_source
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--write", action="store_true", help="refresh the page after you check the change")
    args = parser.parse_args()
    cov.load_env()
    verify(ui_source.verified_pins(), write=args.write)
