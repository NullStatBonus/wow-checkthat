"""Static window and tab candidates from a local Blizzard UI source checkout.

Load describes TOC reachability, not proof that a frame is created in the game.
Templates are used to resolve inherited controls, never emitted as root windows.
Computed Lua names and runtime conditions remain unresolved; active source is
a candidate even when its creation is conditional.
"""
from fnmatch import fnmatchcase
from functools import lru_cache
import os
from pathlib import Path
import re
import subprocess
from xml.parsers import expat

import corpus_scan as corpus


ROOT = Path(__file__).resolve().parents[1]
# Reuse the fake client's game-type directives. Keep the source walk static:
# no Blizzard files are executed. Python supplies the actual TOC names.
SELECT = r'''
local _, _, _, _, H = dofile("tests/harness.lua")()
local M = dofile("tests/fake_uisource.lua")
local root, client = os.getenv("CT_WINDOW_ROOT"), os.getenv("CT_WINDOW_CLIENT")
local types = M.GAME_TYPES[client]
local known = {}
for word in ("standard mainline classic vanilla tbc wrath cata mists camelot forever plunderstorm wowhack wowlabs"):gmatch("%w+") do
    known[word] = true
end
local function recognized(names)
    local any = false
    for word in names:lower():gmatch("%w+") do
        if not known[word] then return false end
        any = true
    end
    return any
end
for line in io.lines() do
    local addon, filename = line:match("^([^\t]+)\t([^\t]+)$")
    local base = root .. "/" .. addon
    local toc = filename and base .. "/" .. filename
    if toc then
        local f = assert(io.open(toc))
        local text = f:read("*a"); f:close()
        local headers = {}
        for line in text:gmatch("[^\r\n]+") do
            if line:match("^%s*##") then
                local selected = H.tocLine(line, client)
                if selected then
                    local key, value = selected:match("^%s*##%s*([^:]+):%s*(.-)%s*$")
                    if key then headers[key:lower()] = value end
                end
            end
        end
        if (headers.allowload or ""):lower() ~= "glue" then
            -- M.tocFiles handles explicit game exclusions. H.tocLine additionally
            -- handles glue, locale, the selected family and game substitutions.
            local filtered = {}
            for line in text:gmatch("[^\r\n]+") do
                local header = line:match("^%s*##%s*AllowLoadGameType:%s*(.*)")
                if not header or recognized(header) then
                    line = line:gsub("%[AllowLoadGameType%s+([^%]]+)%]", function(names)
                        if not recognized(names) then return "" end
                    end)
                    if line:match("^%s*#") or H.tocLine(line, client) then
                        filtered[#filtered+1] = line
                    end
                end
            end
            text = table.concat(filtered, "\n")
            local function resolve(path)
                path = H.tocLine(path, client)
                return path and path:gsub("\\", "/")
            end
            local bootstrap = {}
            for _, path in ipairs(M.tocFiles(text, types, "any", resolve, true)) do bootstrap[path] = true end
            for _, path in ipairs(M.tocFiles(text, types, "any", resolve)) do
                local load = headers.loadondemand == "1" and not bootstrap[path] and "lod" or "startup"
                io.write(addon, "\t", load, "\t", path, "\n")
            end
        end
    end
end
'''


WIDGETS = {"Frame", "Button", "CheckButton", "EditBox", "ScrollFrame", "Slider", "StatusBar",
           "GameTooltip", "ColorSelect", "Model", "PlayerModel", "DressUpModel", "ModelScene",
           "SimpleHTML", "MessageFrame", "ScrollingMessageFrame", "Cooldown", "Minimap", "MovieFrame",
           "Browser", "EventFrame", "EventButton", "EventEditBox", "EventScrollFrame", "DropdownButton",
           "ItemButton", "ContainerFrameItemButton", "UnitButton", "WorldFrame", "CinematicModel",
           "TabardModel", "OffScreenFrame", "ArchaeologyDigSiteFrame", "QuestPOIFrame", "ScenarioPOIFrame"}
NAME = re.compile(r"^[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*$")
TAB = re.compile(r"Tab(?:\d+|Button\d*)?$|Tab[A-Z]", re.ASCII)
PANEL_TEMPLATE = re.compile(r"(?:Portrait|Button|Inset|Basic|Default|PortraitFrame).*FrameTemplate|UIPanel(?:Dialog|Frame)Template")
CREATE = re.compile(r"\b(?:_G\.)?CreateFrame\s*\(")
FUNCTION = re.compile(r"^function\s+([A-Za-z_]\w*)\s*\([^)]*\)(.*?)^end\b", re.M | re.S)
PANEL = re.compile(r"\bUIPanelWindows\s*\[\s*(\"\x00\d+\")\s*\]\s*=\s*\{")
PANEL_CALL = re.compile(r"\bRegisterUIPanel\s*\(\s*([A-Za-z_]\w*)\b")
DIALOG = re.compile(r"\bStaticPopupDialogs\s*\[\s*(\"\x00\d+\")\s*\]\s*=\s*\{")
SHOW = re.compile(r"\b(ShowUIPanel|HideUIPanel|ToggleFrame)\s*\(\s*([A-Za-z_]\w*)\b")
REGISTER = re.compile(r"\b([A-Za-z_]\w*)\s*:\s*Register(?:Unit)?Event\s*\(\s*(\"\x00\d+\")")


def toc_files(directory):
    return sorted(p for p in directory.iterdir() if p.is_file() and p.suffix.casefold() == ".toc")


def selected(root, client, addons):
    # Match H.pickToc's client suffix priority independently of the filesystem's
    # casing. Pass the actual disk filename to Lua, even on an insensitive host.
    suffixes = ("_Camelot", "_Forever", "_Mainline", "") if client == "forever" else ("_Vanilla", "_Classic", "")
    selected_tocs = []
    for addon in addons:
        files = {path.name.casefold(): path.name for path in toc_files(root / addon)}
        for suffix in suffixes:
            filename = files.get((addon + suffix + ".toc").casefold())
            if filename:
                selected_tocs.append(f"{addon}\t{filename}")
                break
    result = subprocess.run(["luajit", "-e", SELECT],
                            env=dict(os.environ, CT_WINDOW_ROOT=str(root), CT_WINDOW_CLIENT=client),
                            input="".join(toc + "\n" for toc in selected_tocs), text=True, capture_output=True,
                            cwd=ROOT, check=True)
    return [(root / addon / path, load) for addon, load, path in
            (line.split("\t") for line in result.stdout.splitlines())]


def candidates(root, addons):
    """Paths named by any TOC, including other tracks and excluded lines."""
    for addon in addons:
        directory = root / addon
        files = None
        for toc in toc_files(directory):
            for line in toc.read_text(encoding="utf-8-sig", errors="replace").splitlines():
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                path = re.sub(r"\s+\[.*$", "", line).replace("\\", "/")
                if Path(path).suffix.lower() not in {".xml", ".lua"}:
                    continue
                path = re.sub(r"\[(?:Family|Game|TextLocale|RegionalTextLocale)\]", "*", path)
                if "*" in path:
                    if files is None:
                        files = sorted(p for p in directory.rglob("*") if p.suffix.lower() in {".xml", ".lua"} and p.is_file())
                    pattern = tuple(part.casefold() for part in Path(path).parts)
                    for candidate in files:
                        parts = tuple(part.casefold() for part in candidate.relative_to(directory).parts)
                        if len(parts) == len(pattern) and all(fnmatchcase(part, token) for part, token in zip(parts, pattern)):
                            yield candidate
                else:
                    yield directory / path


def parse_xml(path):
    """Return XML nodes with source lines and resolved Include/Script file names."""
    parser = expat.ParserCreate(namespace_separator="}")
    nodes, stack = [], []

    def start(tag, attrs):
        tag = tag.split("}")[-1]
        node = dict(tag=tag, attrs=attrs, line=parser.CurrentLineNumber, children=[])
        (stack[-1]["children"] if stack else nodes).append(node)
        stack.append(node)

    parser.StartElementHandler = start
    parser.EndElementHandler = lambda tag: stack.pop()
    parser.ExternalEntityRefHandler = lambda *args: 0
    parser.Parse(path.read_bytes(), True)
    return nodes


def tree(nodes):
    for node in nodes:
        yield node
        yield from tree(node["children"])


def reach(root, files):
    """Follow Lua/XML source references in TOC order. Do not double-count includes."""
    rank = {"unavailable": 0, "lod": 1, "startup": 2}
    known = {}
    xml = {}
    case = {str(p.relative_to(root)).casefold(): p for p in root.rglob("*")
            if p.suffix.lower() in {".xml", ".lua"} and p.is_file()}

    def follow(path, load):
        path = path.resolve()
        try:
            relative = path.relative_to(root)
        except ValueError:
            return
        path = case.get(str(relative).casefold())
        if not path or rank.get(known.get(path), -1) >= rank[load]:
            return
        known[path] = load
        if path.suffix.lower() == ".xml":
            xml[path] = xml.get(path) or parse_xml(path)
            for node in tree(xml[path]):
                if node["tag"] in {"Include", "Script"} and node["attrs"].get("file"):
                    ref = Path(node["attrs"]["file"].replace("\\", "/"))
                    near = path.parent / ref
                    far = root / path.relative_to(root).parts[0] / ref
                    try:
                        found = str(near.resolve().relative_to(root)).casefold() in case
                    except ValueError:
                        continue
                    follow(near if found else far, load)

    for path, load in files:
        follow(path, load)
    return known, xml


def located_lua(text):
    """Use the corpus lexer; retain multiline token line breaks for evidence."""
    out, strings, i = [], [], 0
    while i < len(text):
        match = corpus.TOKEN.search(text, i)
        if not match:
            out.append(text[i:])
            break
        out.append(text[i:match.start()])
        token = match.group(0)
        if match.group(1) is not None or match.group(2) is not None:
            eq = match.group(1) if match.group(1) is not None else match.group(2)
            end = text.find("]" + eq + "]", match.end())
            stop = len(text) if end < 0 else end + len(eq) + 2
            if match.group(2) is not None:
                strings.append(text[match.end():end if end >= 0 else None])
                replacement = ' "\x00%d" ' % (len(strings) - 1)
            else:
                replacement = " "
        elif token.startswith("--"):
            stop, replacement = match.end(), " "
        else:
            strings.append(match.group(3) if match.group(3) is not None else match.group(4))
            stop, replacement = match.end(), ' "\x00%d" ' % (len(strings) - 1)
        out.append(replacement + "\n" * text[match.start():stop].count("\n"))
        i = stop
    return "".join(out), strings


def discover(client, checkout: Path) -> list:
    if client not in {"era", "forever"}:
        raise ValueError(f"unknown client: {client}")
    checkout = Path(checkout).resolve()
    root = checkout / "Interface/AddOns"
    if not root.is_dir():
        raise ValueError(f"no Interface/AddOns beneath {checkout}")
    addons = sorted(p.name for p in root.iterdir() if p.is_dir() and p.name.startswith("Blizzard_"))
    active = selected(root, client, addons)
    all_files = [(p, "unavailable") for p in candidates(root, addons)]
    loads, xml = reach(root, active + all_files)
    rank = {"unavailable": 0, "lod": 1, "startup": 2}
    rows, templates, panels, triggers, named_controls = {}, {}, {}, {}, []
    widget_types = set(WIDGETS)

    def add(name, kind, path, line, parent="", instance=None):
        if not name or not NAME.fullmatch(name):
            return None
        owner_path, owner_line = instance or (path, line)
        row = dict(name=name, addon=owner_path.relative_to(root).parts[0], kind=kind,
                   source=f"{path.relative_to(checkout).as_posix()}:{line}",
                   load=loads[owner_path], controls=[], parent=parent)
        if instance and (owner_path, owner_line) != (path, line):
            row["instance"] = f"{owner_path.relative_to(checkout).as_posix()}:{owner_line}"
        previous = rows.get(name)
        if previous is None or rank[row["load"]] > rank[previous["load"]]:
            rows[name] = row
        return rows[name] if rows[name]["source"] == row["source"] else None

    # Register real XML templates by availability, then instantiate only their
    # named controls under actual concrete roots (including parentKey tabs).
    for path, nodes in xml.items():
        for node in tree(nodes):
            attrs = node["attrs"]
            if (attrs.get("virtual") == "true" or attrs.get("intrinsic") == "true") and attrs.get("name"):
                name = attrs["name"]
                if attrs.get("intrinsic") == "true":
                    widget_types.add(name)
                templates.setdefault(name, []).append((path, node))

    @lru_cache(maxsize=None)
    def template_for(name, path, available, intrinsic=False):
        candidates = [(source, node) for source, node in templates.get(name, ())
                      if (not available or loads[source] != "unavailable")
                      and (not intrinsic or node["attrs"].get("intrinsic") == "true")]
        if not candidates:
            return None
        # When there are multiple definitions, a local declaration is stronger
        # evidence than an unrelated addon with the same name. Equal-ranked
        # alternatives are ambiguous without dependency/runtime load order.
        def score(pair):
            source = pair[0]
            return (source == path, source.parent == path.parent,
                    source.relative_to(root).parts[0] == path.relative_to(root).parts[0],
                    loads[source] != "unavailable")
        best = max(score(pair) for pair in candidates)
        nearest = [pair for pair in candidates if score(pair) == best]
        return nearest[0] if len(nearest) == 1 else None

    def inherited(attrs, seen, available, path, tag=""):
        names = re.split(r"[,\s]+", attrs.get("inherits", ""))
        if template_for(tag, path, available, intrinsic=True):
            names.insert(0, tag)
        for name in names:
            definition = template_for(name, path, available)
            if definition and name not in seen:
                source, template = definition
                branch = seen | {name}
                yield from inherited(template["attrs"], branch, available, source, template["tag"])
                yield source, template["children"], branch

    def root_kind(tag, attrs, name, parent):
        if tag in {"Button", "CheckButton"} and TAB.search(name):
            return "tab"
        if "Dialog" in attrs.get("inherits", "") or "Dialog" in name or name.startswith("StaticPopup"):
            return "dialog"
        if PANEL_TEMPLATE.search(attrs.get("inherits", "")):
            return "panel"
        return "ui-parent-child" if parent == "UIParent" else "window"

    def controls(path, nodes, parent, owner, seen):
        for node in nodes:
            attrs, tag = node["attrs"], node["tag"]
            if attrs.get("virtual") == "true" or attrs.get("intrinsic") == "true":
                continue
            current = parent
            if tag in widget_types:
                explicit = attrs.get("name", "")
                if "$parent" in explicit:
                    explicit = explicit.replace("$parent", parent) if parent and "." not in parent else ""
                key = attrs.get("parentKey")
                actual_parent = attrs.get("parent")
                if actual_parent in {"UIParent", "WorldFrame"} and explicit and "$" not in explicit:
                    candidate = add(explicit, root_kind(tag, attrs, explicit, actual_parent),
                                    path, node["line"], actual_parent, (owner["_path"], owner["_line"]))
                    if candidate is not None:
                        candidate["_path"], candidate["_line"] = owner["_path"], owner["_line"]
                        controls(path, node["children"], explicit, candidate, seen)
                        for source, children, branch in inherited(attrs, seen, candidate["load"] != "unavailable", path, tag):
                            controls(source, children, explicit, candidate, branch)
                        candidate.pop("_path"); candidate.pop("_line")
                    continue
                name = parent + "." + key if key and parent else explicit
                tab = (tag in {"Button", "CheckButton"} or tag.endswith("Button")) and (
                    TAB.search(name.rsplit(".", 1)[-1]) or "Tab" in attrs.get("inherits", ""))
                alias = explicit if explicit and explicit != name else None
                if name and NAME.fullmatch(name):
                    owner["controls"].append(name)
                    if alias and NAME.fullmatch(alias):
                        owner.setdefault("control_aliases", {})[alias] = name

                if tab and name:
                    # The tab's availability follows the concrete instance.
                    tab_row = add(name, "tab", path, node["line"], parent, (owner["_path"], owner["_line"]))
                    if tab_row is not None and alias:
                        tab_row["aliases"] = [alias]
                current = name
                for source, children, branch in inherited(attrs, seen, owner["load"] != "unavailable", path, tag):
                    controls(source, children, current, owner, branch)
            controls(path, node["children"], current, owner, seen)

    for path, nodes in sorted(xml.items()):
        # The outer Ui element has widgets as children. Widgets nested inside a
        # concrete root are controls, not independent top-level windows.
        def roots(nodes):
            for node in nodes:
                attrs, tag = node["attrs"], node["tag"]
                if attrs.get("virtual") == "true" or attrs.get("intrinsic") == "true":
                    continue
                if tag not in widget_types:
                    roots(node["children"])
                    continue
                name, parent = attrs.get("name", ""), attrs.get("parent", "")
                key = attrs.get("parentKey", "")
                keyed = not name and NAME.fullmatch(parent) and re.fullmatch(r"[A-Za-z_]\w*", key)
                if keyed:
                    name = parent + "." + key
                if not name or "$" in name:
                    continue
                owner = add(name, root_kind(tag, attrs, name, parent), path, node["line"], parent)
                if owner is None:
                    continue
                if keyed:
                    named_controls.append((parent, name, owner["load"]))
                owner["_path"], owner["_line"] = path, node["line"]
                controls(path, node["children"], name, owner, set())
                for source, children, branch in inherited(attrs, set(), owner["load"] != "unavailable", path, tag):
                    controls(source, children, name, owner, branch)
                owner.pop("_path"); owner.pop("_line")
        roots(nodes)

    lua_widget_types = {name.casefold(): name for name in sorted(widget_types)}
    for path in sorted(loads):
        if path.suffix.lower() != ".lua":
            continue
        text = path.read_text(encoding="utf-8-sig", errors="replace")
        if not any(word in text for word in ("CreateFrame", "UIPanelWindows", "RegisterUIPanel", "StaticPopupDialogs",
                                             "ShowUIPanel", "RegisterEvent", "RegisterUnitEvent", "ToggleFrame")):
            continue
        code, strings = located_lua(text)
        global_positions = set()
        corpus.global_reads(code, global_positions)
        for match in CREATE.finditer(code):
            if match.start() not in global_positions:
                continue
            args = corpus.call_args(code, match.end() - 1)
            if len(args) < 2:
                continue
            frame, name = (corpus.literal(a, strings) for a in args[:2])
            frame = lua_widget_types.get(frame.casefold()) if frame else None
            parent = ""
            if len(args) > 2 and NAME.fullmatch(args[2]) and args[2] != "nil":
                # A local alias is not evidence of a global parent.
                parent_arg = re.match(r'\s*"\x00\d+"\s*,\s*"\x00\d+"\s*,\s*([A-Za-z_]\w*)',
                                      code[match.end():])
                if parent_arg and match.end() + parent_arg.start(1) in global_positions:
                    parent = args[2]
            template = corpus.literal(args[3], strings) if len(args) > 3 else ""
            if frame is None or not name:
                continue
            tab = frame in {"Button", "CheckButton"} and (TAB.search(name) or "Tab" in (template or ""))
            if parent and NAME.fullmatch(name):
                named_controls.append((parent, name, loads[path]))
            if tab or not parent or parent in {"UIParent", "WorldFrame"} or frame in {"Frame", "ScrollFrame"}:
                add(name, "tab" if tab else "ui-parent-child" if parent == "UIParent" else "window",
                    path, code.count("\n", 0, match.start()) + 1, parent)
        for match in PANEL.finditer(code):
            if match.start() in global_positions and loads[path] != "unavailable":
                name = corpus.literal(match[1], strings)
                panels.setdefault(name, (path, code.count("\n", 0, match.start()) + 1))
        for match in PANEL_CALL.finditer(code):
            # A colon method binds self even when no explicit parameter appears.
            if (match[1] != "self" and match.start() in global_positions and match.start(1) in global_positions
                    and loads[path] != "unavailable"):
                panels.setdefault(match[1], (path, code.count("\n", 0, match.start()) + 1))
        for match in DIALOG.finditer(code):
            if match.start() in global_positions:
                name = corpus.literal(match[1], strings)
                if name:
                    add("StaticPopupDialogs." + name, "dialog", path, code.count("\n", 0, match.start()) + 1)
        if loads[path] != "unavailable":
            for match in SHOW.finditer(code):
                if match.start() in global_positions and match.start(2) in global_positions:
                    triggers.setdefault(match[2], set()).add(match[1])
            for function in FUNCTION.finditer(code):
                for show in SHOW.finditer(function[2]):
                    position = function.start(2) + show.start(2)
                    if position in global_positions:
                        triggers.setdefault(show[2], set()).add(function[1])
            for match in REGISTER.finditer(code):
                if match.start() in global_positions:
                    triggers.setdefault(match[1], set()).add(corpus.literal(match[2], strings))

    for parent, name, load in named_controls:
        if parent in rows and (rows[parent]["load"] == "unavailable") == (load == "unavailable"):
            rows[parent]["controls"].append(name)
    for name, (path, line) in panels.items():
        if name not in rows:
            row = add(name, "panel", path, line)
            if row is not None:
                # The registry names a candidate, but this path cannot establish
                # the availability of its actual frame.
                row["basis"] = "registration-only"
    for name, row in rows.items():
        if name in panels and row["kind"] != "tab":
            row["kind"] = "panel"
        if row["kind"] == "tab" and row["parent"] in rows:
            rows[row["parent"]]["controls"].append(name)
        if name in triggers:
            row["triggers"] = sorted(v for v in triggers[name] if v)
    for row in rows.values():
        row["controls"] = sorted(set(row["controls"]))
        if "control_aliases" in row:
            row["control_aliases"] = dict(sorted(row["control_aliases"].items()))
    return sorted(rows.values(), key=lambda row: row["name"])
