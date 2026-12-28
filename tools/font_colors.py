#!/usr/bin/env python3
"""The text color of each stock font and the templates that the census lacks, for tools/clients/font-colors.json (#1220).

    CT_UI_SOURCE_ERA=<dir> CT_UI_SOURCE_FOREVER=<dir> python3 tools/font_colors.py [--write] [--measured CTCompare.lua]

A font takes its own <Color>, else the one of the font it inherits, else white. Color names take the values of the census (tools/clients/<client>.json).
--measured compares the result with the colors that CTCompare noted in the game (CTCompareDB.notes.fontColors). Only names and numbers are kept.
"""
import argparse
import json
import os
import re
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TARGET = ROOT / "tools/clients/font-colors.json"
WHITE = (255, 255, 255)


def tag(element):
    return element.tag.split("}")[-1]


def stock_fonts(source):
    """{name: (inherited names, attributes of its own <Color> or None)}. The login screen's files are left out."""
    fonts = {}
    for path in sorted(Path(source).rglob("*.xml")):
        text = path.read_text(encoding="utf-8-sig", errors="replace")
        if "<Font" not in text or "Glue" in path.name:
            continue
        for element in ET.fromstring(text):
            if tag(element) not in ("Font", "FontFamily") or not element.get("name"):
                continue
            # A <Color> inside <Shadow> is not the text's. A family has the color in its members.
            shadows = {id(c) for s in element.iter() if tag(s) == "Shadow" for c in s}
            own = next((dict(c.attrib) for c in element.iter() if tag(c) == "Color" and id(c) not in shadows), None)
            inherits = [x.strip() for x in (element.get("inherits") or "").split(",") if x.strip()]
            fonts[element.get("name")] = (inherits, own)
    return fonts


def color_of(name, fonts, constants, seen=()):
    """(red, green, blue) as bytes, or None for a font that names no color."""
    if name not in fonts or name in seen:
        return None
    inherits, own = fonts[name]
    if own:
        channels = constants[own["color"]] if "color" in own else own
        return tuple(int(float(channels.get(c, 0)) * 255 + 0.5) for c in "rgb")
    for parent in reversed(inherits):
        found = color_of(parent, fonts, constants, (*seen, name))
        if found:
            return found
    return None


def resolve(client, source):
    """{name: (red, green, blue)} of each font that the client's census has."""
    census = json.loads((ROOT / f"tools/clients/{client}.json").read_text(encoding="utf-8"))
    constants = {k: v for k, v in census["fields"].items() if isinstance(v, dict) and {"r", "g", "b"} <= set(v)}
    fonts = stock_fonts(source)
    missing = sorted(set(census["fonts"]) - set(fonts))
    if missing:
        raise SystemExit(f"{client}: {source} has no {len(missing)} of the census fonts, such as {missing[0]}")
    return {name: color_of(name, fonts, constants) or WHITE for name in census["fonts"]}


def late_templates(client, source):
    """Names of the templates in Blizzard's XML that the census lacks: most come with an addon that loads on demand."""
    census = json.loads((ROOT / f"tools/clients/{client}.json").read_text(encoding="utf-8"))
    packaged = json.loads((ROOT / "tools/clients/templates.json").read_text(encoding="utf-8"))["clients"][client]
    known, names = {name.lower() for name in (*census["templateNames"], *packaged)}, set()
    for path in Path(source).rglob("*.xml"):
        for element in re.findall(r"<\w+\s[^>]*>", path.read_text(encoding="utf-8-sig", errors="replace")):
            name = re.search(r'\sname="(\w+)"', element)
            if name and re.search(r'\svirtual="true"', element, re.I):
                names.add(name.group(1))
    return sorted(name for name in names if name.lower() not in known)


def measured(path):
    """{name: (red, green, blue)} that CTCompare noted in the game."""
    rows = re.findall(r'^\["(\w+)"\] = "([\d.]+) ([\d.]+) ([\d.]+) [\d.]+"', Path(path).read_text(encoding="utf-8"), re.M)
    return {name: tuple(int(float(c) * 255 + 0.5) for c in rgb) for name, *rgb in rows}


def grouped(colors):
    """{"rrggbb": "names"}. White is the default and is left out."""
    out = {}
    for name in sorted(colors):
        if colors[name] != WHITE:
            out.setdefault("%02x%02x%02x" % colors[name], []).append(name)
    return {code: " ".join(out[code]) for code in sorted(out)}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--measured", help="saved variables of CTCompare from WoW Forever")
    args = parser.parse_args(argv)
    data = json.loads(TARGET.read_text(encoding="utf-8")) if TARGET.exists() else {"format": 1, "clients": {}}
    changed = False
    for client in ("era", "forever"):
        source = os.environ[f"CT_UI_SOURCE_{client.upper()}"]
        colors, templates = resolve(client, source), " ".join(late_templates(client, source))
        if client == "forever" and args.measured:
            game = measured(args.measured)
            wrong = [name for name in sorted(colors) if game.get(name) != colors[name]]
            print(f"forever: {len(colors)} fonts compared with the game, {len(wrong)} differ or were not read {wrong[:5]}")
            if wrong:
                return 1
        entry = data["clients"].setdefault(client, {})
        if entry.get("colors") != grouped(colors):
            entry["colors"], changed = grouped(colors), True
        if entry.get("templates") != templates:
            entry["templates"], changed = templates, True
        print(f"{client}: {len(templates.split())} templates outside the census, {len(colors)} fonts, {sum(c != WHITE for c in colors.values())} not white")
    if args.write:
        TARGET.write_text(json.dumps(data, indent=1) + "\n", encoding="utf-8")
    elif changed:
        print("tools/clients/font-colors.json differs. Run with --write.")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
