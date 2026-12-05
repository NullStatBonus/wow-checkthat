#!/usr/bin/env python3
"""Builds the committed slice of a census manifest: tools/clients/<client>.json.

    python3 tools/client_slice.py MANIFEST BLIZZARD_SOURCE [--review FILE] [--unfiltered-ok] [--keep OLD_SLICE] > tools/clients/<client>.json

MANIFEST is a local census manifest (tests/manifests/<client>-<build>.json, never committed). BLIZZARD_SOURCE is a
checkout of the matching wow-ui-source track. The slice keeps only what the strict fake client needs, all of it names the
game defines: global functions, the function members of C_ namespaces and the methods of each widget type. A function
the census filed as set by addon code (an addon replaced it) is kept when Blizzard's own source names it. Everything else
in the manifest (the tester's addon list, addon globals, strings, numbers, other tables) is left out. Review the output
before committing it: --review FILE writes the names Blizzard's source does not confirm, list by list.

A manifest the census marked "unfiltered" (the client could not tell every game name from an addon's) is refused unless
--unfiltered-ok says its review lists were read.
"""
import json
import os
import re
import sys

TOKEN = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


CALLED = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*)\s*\(")
ASSIGNED = re.compile(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=[^=]", re.M)  # a global set at file scope, as Deprecated_*.lua does
DOC_FUNCTION = re.compile(r'Name = "([A-Za-z0-9_]+)",\s*Type = "Function"')
DEFINED = re.compile(r"^\s*(?:function\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(|([A-Za-z_][A-Za-z0-9_]*)\s*=\s*function\b)", re.M)  # a global function Blizzard's Lua defines


def source_names(root):
    """Every identifier in Blizzard's source; the names it calls, assigns or defines as functions (with the documented ones); and the
    global functions its Lua defines, such as those of a load-on-demand UI a census taken before it loaded does not see."""
    words, called, defined = set(), set(), set()
    for base, _, files in os.walk(root):
        for n in files:
            if n.endswith((".lua", ".xml")):
                with open(os.path.join(base, n), encoding="utf-8", errors="ignore") as f:
                    text = f.read()
                words.update(TOKEN.findall(text))
                called.update(CALLED.findall(text))
                called.update(ASSIGNED.findall(text))
                if n.endswith(".lua"):
                    defined.update(a or b for a, b in DEFINED.findall(text))
                if "Blizzard_APIDocumentationGenerated" in base:
                    called.update(DOC_FUNCTION.findall(text))
    return words, called, defined


def review(s, words):
    return {
        "functions not named in Blizzard source": [n for n in s["functions"] if n not in words],
        "C_ namespaces not named in Blizzard source": [t for t in s["namespaces"] if t not in words],
        "C_ functions not named in Blizzard source": [t + "." + k for t, v in s["namespaces"].items() for k in v if k not in words],
        "widget methods not named in Blizzard source": sorted({m for v in s["widgets"].values() for m in v if m not in words}),
    }


CENSUS_ADDONS = ("CheckThat", "CTProbe", "!CTEarly")   # the addons a census may run beside: none replaces a game function at load


def other_addons(manifest):
    """The loaded addons the census lists besides CheckThat and CTProbe. A manifest with no list (an older census) has none."""
    return [n for n in manifest.get("addons") or [] if n not in CENSUS_ADDONS]


# Name prefixes of what CheckThat and CTProbe create themselves (their frames and the Ace libraries CheckThat embeds): a
# census runs beside them, and a named frame an addon made is not the game's.
OWN_PREFIXES = ("CheckThat", "CTProbe", "Ace", "LibStub", "CallbackHandler", "LibDeflate", "LibDBIcon")


def game_data(manifest):
    """The rev 2 data of a census (values, strings, enums, tables beyond C_, frames, scripts, templates) for the complete
    fake client (offline level 7), or {} for an older census. Names CheckThat or CTProbe made are left out."""
    if (manifest.get("rev") or 1) < 2:
        return {}
    own = lambda n: n.startswith(OWN_PREFIXES)
    tables = {t: {k: v for k, v in mem.items()} for t, mem in (manifest.get("tables") or {}).items()
              if not t.startswith("C_") and t != "Enum" and not own(t)}
    return {
        "values": {k: v for k, v in sorted((manifest.get("values") or {}).items()) if not own(k)},
        "strings": {k: v for k, v in sorted((manifest.get("strings") or {}).items()) if not own(k)},
        "enums": {k: dict(sorted(v.items())) for k, v in sorted((manifest.get("enums") or {}).items())},
        "tables": {t: dict(sorted(m.items())) for t, m in sorted(tables.items()) if m},
        "keyed": {t: dict(sorted(m.items())) for t, m in sorted((manifest.get("keyed") or {}).items()) if not own(t)},
        "fields": {p: dict(sorted(m.items())) for p, m in sorted((manifest.get("fields") or {}).items()) if not own(p) and not p.startswith("C_")},
        "nested": {p: dict(sorted(m.items())) for p, m in sorted((manifest.get("nested") or {}).items()) if not own(p) and not p.startswith("C_")},
        # rev 4 (#393): a frame carries "objType" (the type its metatable names) where it differs from its kind
        "frames": {n: f for n, f in sorted((manifest.get("frames") or {}).items()) if not own(n) and not f.get("forbidden")},
        "scripts": {k: sorted(v) for k, v in sorted((manifest.get("scripts") or {}).items())},
        "templateNames": {n: t for n, t in sorted((manifest.get("templates") or {}).items()) if not own(n)},
        "proxies": sorted(manifest.get("proxies") or []),
        "locale": manifest.get("locale"),
        # rev 3 (#369): fixed client values for offline level 8
        **({"returns": {k: {"n": len(v), "v": {str(i + 1): x for i, x in enumerate(v) if x is not None}}   # no JSON null: positions as keys
                     for k, v in sorted((manifest.get("returns") or {}).items())}, "cvars": dict(sorted((manifest.get("cvars") or {}).items())),
            "fonts": {k: v for k, v in sorted((manifest.get("fonts") or {}).items()) if not own(k)},
            "qualityColors": dict(sorted((manifest.get("qualityColors") or {}).items()))} if (manifest.get("rev") or 1) >= 3 else {}),
    }


def build(manifest, called, previous=None, defined=frozenset()):
    """called: the names Blizzard's source calls, assigns or documents. An addon-replaced function is kept only then.
    previous: the committed slice this one replaces. A function of it that this census lacks is kept when Blizzard's Lua
    defines it: a load-on-demand UI (Blizzard_TradeSkillUI) that was loaded in the older census session only."""
    g = manifest["globals"]
    functions = {k for k, v in g.items() if v == "function"}
    functions |= {k for k, v in (manifest.get("insecure") or {}).items() if v == "function" and k in called}
    if previous:
        functions |= {k for k in previous.get("functions", []) if k in defined}
    namespaces = {t: sorted(k for k, v in mem.items() if v == "function")
                  for t, mem in manifest["tables"].items() if t.startswith("C_")}
    return {"functions": sorted(functions), "namespaces": {t: v for t, v in sorted(namespaces.items()) if v},
            "widgets": {w: sorted(v) for w, v in sorted(manifest["widgets"].items())}, "game": game_data(manifest)}


def render(manifest, s):
    head = [("format", 1), ("client", manifest["client"]), ("build", manifest["build"]), ("interface", manifest["interface"]),
            ("source", "in-game census of %s (/ct census); game-defined names only" % manifest["date"])]
    out = ["{"] + ["  %s: %s," % (json.dumps(k), json.dumps(v)) for k, v in head]
    out.append('  "functions": [')
    out += ["    %s%s" % (json.dumps(n), "," if i < len(s["functions"]) - 1 else "") for i, n in enumerate(s["functions"])]
    out += ["  ],", '  "namespaces": {']
    ns = list(s["namespaces"].items())
    out += ["    %s: %s%s" % (json.dumps(t), json.dumps(v), "," if i < len(ns) - 1 else "") for i, (t, v) in enumerate(ns)]
    out += ["  },", '  "widgets": {']
    ws = list(s["widgets"].items())
    out += ["    %s: %s%s" % (json.dumps(w), json.dumps(v), "," if i < len(ws) - 1 else "") for i, (w, v) in enumerate(ws)]
    out += ["  }"]
    for key, value in (s.get("game") or {}).items():   # one entry a line, so a new census diffs line by line
        if isinstance(value, dict):
            items = list(value.items())
            out[-1] += ","
            out.append("  %s: {" % json.dumps(key))
            out += ["    %s: %s%s" % (json.dumps(k), json.dumps(v, ensure_ascii=False), "," if i < len(items) - 1 else "") for i, (k, v) in enumerate(items)]
            out.append("  }")
        else:
            out[-1] += ","
            out.append("  %s: %s" % (json.dumps(key), json.dumps(value)))
    out += ["}"]
    return "\n".join(out) + "\n"


def main():
    import argparse
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("manifest"); p.add_argument("source"); p.add_argument("--review"); p.add_argument("--unfiltered-ok", action="store_true")
    p.add_argument("--other-addons-ok", action="store_true", help="slice a census taken with addons other than CheckThat and CTProbe loaded (a function they replaced inside a C_ table is missing from it, #289)")
    p.add_argument("--keep", metavar="SLICE", help="the committed slice this one replaces: keep its functions this census lacks that Blizzard's Lua defines (a load-on-demand UI loaded in the older session only)")
    a = p.parse_args()
    with open(a.manifest, encoding="utf-8") as f:
        manifest = json.load(f)
    others = other_addons(manifest)
    if others and not a.other_addons_ok:
        sys.exit("the census was taken with other addons loaded (%s): a function they replaced inside a C_ table is missing from it. "
                 "Take it again with only CheckThat and CTProbe, or pass --other-addons-ok" % ", ".join(others))
    if manifest.get("unfiltered") and not a.unfiltered_ok:
        sys.exit("the census is unfiltered: read the --review lists, then pass --unfiltered-ok")
    words, called, defined = source_names(a.source)
    previous = None
    if a.keep:
        with open(a.keep, encoding="utf-8") as f:
            previous = json.load(f)
    s = build(manifest, called, previous, defined)
    if a.review:
        r = review(s, words)
        if previous:
            census = {k for k, v in manifest["globals"].items() if v == "function"} | set((manifest.get("insecure") or {}))
            r["functions kept from the previous slice"] = [n for n in s["functions"] if n not in census]
        with open(a.review, "w", encoding="utf-8") as f:
            json.dump(r, f, indent=1)
    sys.stdout.write(render(manifest, s))


if __name__ == "__main__":
    main()
