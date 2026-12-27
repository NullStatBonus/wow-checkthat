#!/usr/bin/env python3
"""Corpus scan (#395): rank the game API, events, templates and helpers by how many addons use them.

The fetch and scan commands never run addon code. The seeded command runs trusted tests. The corpus is the pinned list in tools/corpus.json (public
repositories, each at a commit). Sources are fetched to build/corpus (git-ignored). The output, tools/clients/usage.json,
holds only game-defined names (matched against the client census slices) and counts: never addon code or addon names.

  python3 tools/corpus_scan.py fetch            # download the pinned corpus (sparse: .lua, .xml, .toc, .pkgmeta)
  python3 tools/corpus_scan.py scan             # write tools/clients/usage.json
  python3 tools/corpus_scan.py scan --local DIR --out build/usage-local.json   # an AddOns folder instead (each folder a family)
"""
import argparse
import concurrent.futures
import hashlib
import json
import os
import re
import subprocess
import sys
import shutil
import tempfile
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
CORPUS = os.path.join(HERE, "corpus.json")
CACHE = os.path.join(ROOT, "build", "corpus")
OUT = os.path.join(HERE, "clients", "usage.json")
CLIENTS = ("era", "forever")
FORMAT = 1

# ---------------------------------------------------------------- Lua lexing


TOKEN = re.compile(r"""--\[(=*)\[|--[^\n]*|\[(=*)\[|"((?:\\.|[^"\\\n])*)"?|'((?:\\.|[^'\\\n])*)'?""")


def lex_lua(src):
    """Splits Lua source into code (comments dropped, each string literal replaced by a placeholder) and the literals."""
    out, strings, i, n = [], [], 0, len(src)
    while True:
        m = TOKEN.search(src, i)
        if not m:
            out.append(src[i:])
            break
        out.append(src[i:m.start()])
        tok = m.group(0)
        if m.group(1) is not None or m.group(2) is not None:
            eq = m.group(1) if m.group(1) is not None else m.group(2)
            end = src.find("]" + eq + "]", m.end())
            stop = n if end < 0 else end + len(eq) + 2
            if m.group(2) is not None:
                strings.append(src[m.end():stop - len(eq) - 2 if end >= 0 else n])
                out.append(' "\x00%d" ' % (len(strings) - 1))
            else:
                out.append(" ")
            i = stop
            continue
        if tok.startswith("--"):
            out.append(" ")
        else:
            strings.append(m.group(3) if m.group(3) is not None else m.group(4))
            out.append(' "\x00%d" ' % (len(strings) - 1))
        i = m.end()
    return "".join(out), strings


STR = re.compile(r'"\x00(\d+)"')


def call_args(code, start):
    """The top-level arguments of the call whose "(" is at start, as raw text."""
    depth, args, cur, i = 0, [], [], start
    while i < len(code):
        c = code[i]
        if c in "([{":
            depth += 1
            if depth == 1:
                i += 1
                continue
        elif c in ")]}":
            depth -= 1
            if depth == 0:
                args.append("".join(cur).strip())
                return args
        elif c == "," and depth == 1:
            args.append("".join(cur).strip())
            cur = []
            i += 1
            continue
        cur.append(c)
        i += 1
    return args


def literal(arg, strings):
    m = STR.fullmatch(arg.strip())
    return strings[int(m.group(1))] if m else None


# ---------------------------------------------------------------- census names


def load_census(client):
    with open(os.path.join(HERE, "clients", client + ".json"), encoding="utf-8") as f:
        d = json.load(f)
    with open(os.path.join(HERE, "events", client + ".json"), encoding="utf-8") as f:
        ev = json.load(f)
    events = set(ev["events"])
    templates = set(d.get("templateNames") or {})
    try:
        with open(os.path.join(HERE, "clients", "templates.json"), encoding="utf-8") as f:
            templates.update((json.load(f).get("clients", {}).get(client) or {}).keys())
    except OSError:
        pass
    # H4 confirms the Forever module loads on demand. Its XML and option Lua
    # define these previously censused names even when the login snapshot lacks them.
    frames, tables = set(d.get("frames") or {}), set(d.get("tables") or {})
    if client == "forever":
        frames.update(("PlayerChoiceFrame", "GenericPlayerChoiceToggleButton",
                       "TorghastPlayerChoiceToggleButton", "CypherPlayerChoiceToggleButton"))
        tables.add("PlayerChoiceBaseOptionTemplateMixin")
    methods = set()
    for ms in (d.get("widgets") or {}).values():
        methods.update(ms)
    scripts = set()
    for ss in (d.get("scripts") or {}).values():
        scripts.update(ss)
    return {
        "functions": set(d.get("functions") or []),
        "namespaces": {k: set(v) for k, v in (d.get("namespaces") or {}).items()},
        "frames": frames,
        "tables": tables,
        "table_methods": {name: {key for key, value in row.items() if value == "function"}
                          for name, row in d.get("tables", {}).items() if isinstance(row, dict)},
        "values": set(d.get("values") or {}),
        "strings": set(d.get("strings") or {}),
        "enums": set(d.get("enums") or {}),
        "events": events,
        "templates": templates,
        "methods": methods,
        "scripts": scripts,
    }


# ---------------------------------------------------------------- extraction

# Lua's own standard library: LuaJIT answers these, so they say nothing about the fake client's coverage.
LUA_STD = set("""assert collectgarbage error getmetatable ipairs next pairs pcall print rawequal rawget rawlen rawset select
setmetatable tonumber tostring type unpack xpcall require module load loadfile dofile gcinfo newproxy _G _VERSION
table math string bit coroutine os io debug""".split())

LOCAL = re.compile(r"(?<![.:\w])local\s+(?:function\s+)?([A-Za-z_]\w*(?:\s*,\s*[A-Za-z_]\w*)*)")
ALIAS = re.compile(r"(?<![.:\w])local\s+([A-Za-z_]\w*)\s*=\s*(?:_G\s*\.\s*)?\1\b(?!\s*[.:\[(])")
FOR_IN = re.compile(r"(?<![.:\w])for\s+([A-Za-z_]\w*(?:\s*,\s*[A-Za-z_]\w*)*)\s+in\b")
FOR_NUM = re.compile(r"(?<![.:\w])for\s+([A-Za-z_]\w*)\s*=")
PARAMS = re.compile(r"(?<![.:\w])function\b[\w\s.:]*\(([\w\s,]*)")
# A name followed by a single "=" is an assignment target or a table key ({ class = ... }): not a read of a game global.
IDENT = re.compile(r"(?<![.:\w])([A-Za-z_]\w*)\b(?!\s*=(?!=))")
CNS = re.compile(r"(?<![.:\w])(C_\w+)\s*\.\s*([A-Za-z_]\w*)")
ENUM = re.compile(r"(?<![.:\w])Enum\s*\.\s*([A-Za-z_]\w*)")
GDOT = re.compile(r"(?<![.:\w])_G\s*\.\s*([A-Za-z_]\w*)")
METHOD = re.compile(r":\s*([A-Za-z_]\w*)\s*\(")
CREATE = re.compile(r"(?<![.:\w])CreateFrame\s*\(")
SCRIPT_CALL = re.compile(r":\s*(?:SetScript|HookScript)\s*\(")
HOOK = re.compile(r"(?<![.:\w])(?:_G\s*\.\s*)?hooksecurefunc\s*\(")
HOOK_OWNER = re.compile(r"\s*((?:_G\s*\.\s*)?([A-Za-z_]\w*))\s*,")
TABLE_CALL = re.compile(r"(?<![.:\w])(?:(function)\s+)?(?:_G\s*\.\s*)?([A-Za-z_]\w*)\s*\.\s*([A-Za-z_]\w*)\s*\(")
# Only an immediate hook using the loop variable is evidence for the literal list.
HOOK_LIST = re.compile(
    r"\bfor\s+\w+\s*,\s*(\w+)\s+in\s+(ipairs)\s*\(\s*\{([^{}]*)\}\s*\)\s*do\s+"
    r"(?:if\s+)?(?:\w+\s*[.:]\s*HookGlobal|(hooksecurefunc))\s*\(\s*\1\s*,")
LUA_FEATURES = {
    "debugstack": re.compile(r"(?<![.:\w])debugstack\s*\("),
    "goto": re.compile(r"(?<![.:\w])goto\s+[A-Za-z_]"),
    "getfenv/setfenv": re.compile(r"(?<![.:\w])[gs]etfenv\s*\("),
    "loadstring": re.compile(r"(?<![.:\w])loadstring\s*\("),
    "securecall": re.compile(r"(?<![.:\w])securecall\s*\("),
    "hooksecurefunc": HOOK,
    "coroutine": re.compile(r"(?<![.:\w])coroutine\s*\."),
}
POSITIONAL = re.compile(r"%\d+\$")

XML_TAG = re.compile(r"<\s*([A-Za-z]\w*)")
XML_ATTR = re.compile(r'\b(inherits|mixin|parentKey|parentArray|virtual|intrinsic|secureMixin)\s*=\s*"([^"]*)"')
XML_SCRIPT = re.compile(r"<\s*(On[A-Z]\w*|PostClick|PreClick)\b")


BLOCK_WORDS = re.compile(r"(?<![.:\w])(function|do|if|repeat|elseif|else|end|until)\b")

def global_reads(code, positions=None):
    """The names the code reads that are not a local, parameter or loop name in scope at that point (an alias such as local max = max still reads the global).
    A name a function declares as its parameter hides the global only inside that function; the same name read elsewhere in the file still counts."""
    events = []   # (position, order, kind, data); order puts a block word before a declaration at the same position
    declared = set()   # the start of every declared name: not a read
    def names_of(m, group, kind, at):
        text = m.group(group)
        for n in re.finditer(r"[A-Za-z_]\w*", text):
            declared.add(m.start(group) + n.start())
        events.append((at, 1, kind, [n.group() for n in re.finditer(r"[A-Za-z_]\w*", text)]))
    alias_starts = {m.start() for m in ALIAS.finditer(code)}
    for m in LOCAL.finditer(code):
        if m.start() in alias_starts:
            for n in re.finditer(r"[A-Za-z_]\w*", m.group(1)):
                declared.add(m.start(1) + n.start())   # the alias itself is no read of a game name, but declares nothing
        else:
            names_of(m, 1, "local", m.start() if re.match(r"local\s+function\b", m.group()) else m.end())   # a local function is in scope inside its own body
    for m in FOR_IN.finditer(code):
        names_of(m, 1, "for", m.end())
    for m in FOR_NUM.finditer(code):
        names_of(m, 1, "for", m.end())
    for m in PARAMS.finditer(code):
        names_of(m, 1, "param", m.end(1))
    for m in BLOCK_WORDS.finditer(code):
        events.append((m.start(), 0, "word", m.group(1)))
    for m in IDENT.finditer(code):
        if m.start(1) not in declared:
            events.append((m.start(1), 2, "read", m.group(1)))
    events.sort(key=lambda e: (e[0], e[1]))
    scopes, pending, out = [set()], set(), set()   # pending: loop names, owned by the next do block
    for pos, _, kind, data in events:
        if kind == "word":
            if data in ("function", "if", "repeat"):
                scopes.append(set())
            elif data == "do":
                scopes.append(set(pending)); pending = set()
            elif data in ("elseif", "else"):
                if len(scopes) > 1:
                    scopes[-1] = set()
            elif len(scopes) > 1:   # end, until
                scopes.pop()
        elif kind == "for":
            pending |= set(data)
        elif kind == "param":
            scopes[-1] |= set(data)
        elif kind == "local":
            scopes[-1] |= set(data)
        elif not any(data in s for s in scopes):
            out.add(data)
            if positions is not None:
                positions.add(pos)
    return out

def scan_lua(src, census, found):
    code, strings = lex_lua(src)
    cat = found.setdefault
    for m in CNS.finditer(code):
        ns, member = m.group(1), m.group(2)
        if member in census["namespaces"].get(ns, ()):
            cat("cApi", set()).add(ns + "." + member)
    for m in ENUM.finditer(code):
        if m.group(1) in census["enums"]:
            cat("enums", set()).add(m.group(1))
    # A name the file declares local is the file's own, unless it is an alias of the global (local max = max).
    positions = set()
    names = global_reads(code, positions) | set(GDOT.findall(code))
    for m in TABLE_CALL.finditer(code):
        declaration, owner, member = m.groups()
        if not declaration and m.start() in positions and member in census.get("table_methods", {}).get(owner, ()):
            cat("tableCalls", set()).add(owner + "." + member)
    if "HookGlobal" in code or "hooksecurefunc" in code:
        for m in HOOK_LIST.finditer(code):
            if m.start(2) not in positions or (m.group(4) and m.start(4) not in positions):
                continue
            for arg in call_args(code, m.start(3) - 1):
                key = literal(arg, strings)
                if key in census["functions"]:
                    cat("hookCandidates", set()).add(key)
    for name in names - LUA_STD:
        if name in census["functions"]:
            cat("api", set()).add(name)
        elif name in census["frames"]:
            cat("frames", set()).add(name)
        elif name in census["tables"]:
            cat("tables", set()).add(name)
        elif name in census["values"]:
            cat("values", set()).add(name)
        elif name in census["strings"]:
            cat("strings", set()).add(name)
    for m in METHOD.finditer(code):
        if m.group(1) in census["methods"]:
            cat("widgetMethods", set()).add(m.group(1))
    for s in strings:
        if s in census["events"]:
            cat("events", set()).add(s)
        if POSITIONAL.search(s):
            cat("lua", set()).add("format positional %n$")
    for m in CREATE.finditer(code):
        args = call_args(code, m.end() - 1)
        if len(args) >= 4:
            t = literal(args[3], strings)
            for name in (t or "").split(","):
                if name.strip() in census["templates"]:
                    cat("templates", set()).add(name.strip())
    for m in SCRIPT_CALL.finditer(code):
        args = call_args(code, m.end() - 1)
        s = args and literal(args[0], strings)
        if s and s in census["scripts"]:
            cat("scripts", set()).add(s)
    # Hook registration does not call the target. Only resolve literal, global owners.
    for m in HOOK.finditer(code):
        if m.start() not in positions:
            continue
        args = call_args(code, m.end() - 1)
        owner = HOOK_OWNER.match(code, m.end())
        if owner and len(args) >= 3:
            if owner.start(1) not in positions:
                continue
            ns = owner.group(2)
            s = literal(args[1], strings)
            if ns != "_G":
                if s in census["namespaces"].get(ns, ()) or s in census.get("table_methods", {}).get(ns, ()):
                    cat("hooks", set()).add(ns + "." + s)
                continue
        else:
            s = args and literal(args[0], strings)
        if s and s in census["functions"]:
            cat("hooks", set()).add(s)
    for feature, rx in LUA_FEATURES.items():
        if rx.search(code):
            cat("lua", set()).add(feature)


def scan_xml(src, census, found):
    src = re.sub(r"<!--.*?-->", " ", src, flags=re.S)
    cat = found.setdefault
    for tag in XML_TAG.findall(src):
        cat("xml", set()).add("<%s>" % tag)
    for key, value in XML_ATTR.findall(src):
        if key == "virtual" and value.lower() == "true":
            cat("xml", set()).add('virtual="true"')
        elif key in ("inherits",):
            for name in value.split(","):
                if name.strip() in census["templates"]:
                    cat("templates", set()).add(name.strip())
        elif key in ("mixin", "secureMixin"):
            for name in value.split(","):
                if name.strip() in census["tables"]:
                    cat("tables", set()).add(name.strip())
        else:
            cat("xml", set()).add(key + "=")
    for name in XML_SCRIPT.findall(src):
        if name in census["scripts"]:
            cat("scripts", set()).add(name)
    # Inline Lua in <Script> and handler bodies.
    for body in re.findall(r"<\s*(?:Script|On[A-Z]\w*|PostClick|PreClick)\b[^>]*>(.*?)</", src, flags=re.S):
        scan_lua(body.replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&").replace("&quot;", '"'), census, found)


# ---------------------------------------------------------------- families and libraries

LIBDIR = re.compile(r"(?:^|/)(?:libs?|libraries|externals?)/([^/]+)/", re.I)
INTERFACE = re.compile(r"^\s*##\s*Interface\s*:\s*(.+)$", re.M | re.I)


def lib_key(name):
    name = re.sub(r"[-_.]?\d+([._-]\d+)*$", "", name.strip().lower())
    return re.sub(r"[^a-z0-9]", "", name)


def toc_clients(tocs):
    """Which clients a family targets, from its TOC files: Era is an interface of 115xx; Forever is 160xx or the _Camelot or
    _Forever suffix."""
    out = set()
    for path, text in tocs:
        base = os.path.basename(path).lower()
        nums = []
        for line in INTERFACE.findall(text):
            nums += [int(x) for x in re.findall(r"\d+", line)]
        if any(11500 <= v < 11600 for v in nums):
            out.add("era")
        if any(16000 <= v < 17000 for v in nums) or re.search(r"[-_](camelot|forever)\.toc$", base):
            out.add("forever")
    return out


def walk(folder):
    for dirpath, dirnames, filenames in os.walk(folder):
        dirnames[:] = [d for d in dirnames if not d.startswith(".")]
        for fn in filenames:
            if fn.lower().endswith((".lua", ".xml", ".toc")) or fn == ".pkgmeta":
                p = os.path.join(dirpath, fn)
                yield os.path.relpath(p, folder).replace(os.sep, "/"), p


def read(p):
    with open(p, encoding="utf-8", errors="replace") as f:
        return f.read()


def scan_family(folder, census_by_client, library=False):
    """One family: its direct use per client, the libraries it bundles (key -> use per client), the library names it
    references and the clients its TOC files target."""
    direct = {c: {} for c in census_by_client}
    libs, refs, tocs = {}, set(), []
    for rel, p in walk(folder):
        low = rel.lower()
        if low.endswith(".toc"):
            src = read(p)
            if not LIBDIR.search(rel):  # an embedded library can support more clients than its host
                tocs.append((rel, src))
            refs.update(lib_key(m) for m in LIBDIR.findall(src))
            continue
        if low.endswith(".pkgmeta") or low.endswith("embeds.xml"):
            refs.update(lib_key(m) for m in LIBDIR.findall(read(p)))
        if rel == ".pkgmeta":
            continue
        m = LIBDIR.search(rel)
        if library and not m:
            top = rel.split("/")[0] if "/" in rel else os.path.basename(folder.rstrip("/"))
            key = lib_key(top)
        else:
            key = lib_key(m.group(1)) if m else None
        src = read(p)
        for client, census in census_by_client.items():
            found = libs.setdefault(key, {}).setdefault(client, {}) if key else direct[client]
            (scan_xml if low.endswith(".xml") else scan_lua)(src, census, found)
    return {"direct": direct, "libs": libs, "refs": refs | set(libs) - {None}, "clients": toc_clients(tocs)}


def merge(into, found):
    for cat, names in found.items():
        into.setdefault(cat, set()).update(names)


def rank(families, libraries, census_by_client):
    """usage[client][category][name] = [uses, direct, libs]: uses counts the families whose own code or bundled or
    referenced libraries use the name; direct counts their own code only; libs counts the libraries that use it."""
    usage, counts = {}, {}
    for client in census_by_client:
        table = {}
        members = [f for f in families if client in f["clients"]]
        counts[client] = len(members)
        for fam in members:
            seen = {}
            merge(seen, fam["direct"][client])
            direct_names = {(c, n) for c, ns in fam["direct"][client].items() for n in ns}
            for key in fam["refs"]:
                lib = libraries.get(key)
                if lib and client in lib:
                    merge(seen, lib[client])
            for cat, names in seen.items():
                for name in names:
                    row = table.setdefault(cat, {}).setdefault(name, [0, 0, 0])
                    row[0] += 1
                    if (cat, name) in direct_names:
                        row[1] += 1
        for lib in libraries.values():
            for cat, names in (lib.get(client) or {}).items():
                for name in names:
                    table.setdefault(cat, {}).setdefault(name, [0, 0, 0])[2] += 1
        usage[client] = {cat: dict(sorted(rows.items(), key=lambda kv: (-kv[1][0], -kv[1][2], kv[0])))
                         for cat, rows in sorted(table.items())}
    return usage, counts


def collect(folders, census_by_client):
    families, libraries = [], {}
    for folder, library in folders:
        fam = scan_family(folder, census_by_client, library)
        for key, per_client in fam["libs"].items():
            if key is None:
                continue
            lib = libraries.setdefault(key, {})
            for client, found in per_client.items():
                merge(lib.setdefault(client, {}), found)
        if library:
            continue
        if not fam["clients"]:
            continue
        families.append(fam)
    return families, libraries


# ---------------------------------------------------------------- fetch


def repo_dir(repo):
    return os.path.join(CACHE, repo.replace("/", "__"))


def fetch_one(entry):
    d = repo_dir(entry["repo"])
    stamp = os.path.join(d, ".ct-ref")
    if os.path.exists(stamp) and read(stamp).strip() == entry["ref"]:
        return entry["repo"], "cached"
    os.makedirs(d, exist_ok=True)
    run = lambda *a: subprocess.run(["git", "-C", d, *a], check=True, capture_output=True, text=True)
    if not os.path.isdir(os.path.join(d, ".git")):
        run("init", "-q")
        run("remote", "add", "origin", "https://github.com/%s.git" % entry["repo"])
    run("sparse-checkout", "set", "--no-cone", "*.lua", "*.xml", "*.toc", "*.TOC", "/.pkgmeta")
    run("fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", entry["ref"])
    run("checkout", "-q", "--force", "FETCH_HEAD")
    with open(stamp, "w") as f:
        f.write(entry["ref"] + "\n")
    return entry["repo"], "fetched"


def load_corpus():
    with open(CORPUS, encoding="utf-8") as f:
        return json.load(f)


def cmd_fetch(args):
    entries = load_corpus()["repos"]
    failed = []
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        futures = {pool.submit(fetch_one, e): e for e in entries}
        for fut in concurrent.futures.as_completed(futures):
            try:
                repo, state = fut.result()
                print(state, repo)
            except subprocess.CalledProcessError as exc:
                failed.append(futures[fut]["repo"])
                print("failed", futures[fut]["repo"], (exc.stderr or "").strip()[:200], file=sys.stderr)
    return 1 if failed else 0


def cmd_scan(args):
    census = {c: load_census(c) for c in CLIENTS}
    if args.local:
        folders = []
        for root in args.local:
            folders += [(os.path.join(root, d), False) for d in sorted(os.listdir(root))
                        if os.path.isdir(os.path.join(root, d)) and not d.startswith(".")]
        source = "local AddOns folders"
        out = args.out or os.path.join(ROOT, "build", "usage-local.json")
    else:
        corpus = load_corpus()
        folders = []
        for e in corpus["repos"]:
            d = repo_dir(e["repo"])
            if not os.path.isdir(d):
                print("not fetched (run fetch first):", e["repo"], file=sys.stderr)
                return 1
            folders.append((d, bool(e.get("library"))))
        source = "tools/corpus.json (%d repositories)" % len(folders)
        out = args.out or OUT
    families, libraries = collect(folders, census)
    usage, counts = rank(families, libraries, census)
    doc = {"format": FORMAT, "source": source, "families": counts, "libraries": len(libraries),
           "columns": ["uses", "direct", "libs"], "usage": usage}
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        f.write(dumps(doc))
    print("wrote", os.path.relpath(out, ROOT), "families", counts, "libraries", len(libraries))
    return 0


def dumps(doc):
    """JSON with one name per line, so a new scan diffs by name."""
    head = {k: v for k, v in doc.items() if k != "usage"}
    lines = [json.dumps(head, sort_keys=True)[:-1] + ', "usage": {']
    clients = list(doc["usage"].items())
    for ci, (client, cats) in enumerate(clients):
        lines.append(' %s: {' % json.dumps(client))
        cat_items = list(cats.items())
        for ki, (cat, rows) in enumerate(cat_items):
            lines.append('  %s: {' % json.dumps(cat))
            row_items = list(rows.items())
            for ri, (name, row) in enumerate(row_items):
                lines.append('   %s: %s%s' % (json.dumps(name, ensure_ascii=False), json.dumps(row), "," if ri < len(row_items) - 1 else ""))
            lines.append('  }' + ("," if ki < len(cat_items) - 1 else ""))
        lines.append(' }' + ("," if ci < len(clients) - 1 else ""))
    lines.append("}}")
    return "\n".join(lines) + "\n"


# Each change must match once and produce this exact assertion diagnostic.
SEEDS = {
    "power-cap": ('frame:RegisterEvent("UNIT_MAXPOWER")', 'frame:UnregisterEvent("UNIT_MAXPOWER")',
                  "power after capacity change: expected 30/80, got 30/100"),
    "load": ("SeedLib.revision", "0", "dependency revision: expected 4, got 0"),
    "migration": ("SeedDB.count = SeedDB.old", "SeedDB.count = 0", "migrated count: expected 17, got 0"),
    "events": ('button:RegisterEvent("BAG_UPDATE")', "", "bag event: expected true, got nil"),
    "combat": ("and ns.pending", "and not ns.pending", "combat recovery: expected true, got nil"),
    "server": ("ns.balance = GetMoney()", "ns.balance = 150", "settled balance: expected 50, got 150"),
    "settings": ("not SeedDB.enabled", "SeedDB.enabled", "saved click: expected true, got false"),
    "disabled": ("SeedDB.enabled == nil", "not SeedDB.enabled", "disabled after reload: expected false, got true"),
    "keyboard": ('key == "ESCAPE"', 'key == "ENTER"', "escape hides button: expected false, got true"),
    "search-result": ("if self:GetText() == query then", "if true then",
                      "latest search result: expected aé, got a"),
    "search-enter": ("ns.submitted = self:GetText()", "ns.submitted = ns.result",
                     "submitted query: expected ab, got a"),
    "scroll": ("ns.row - delta", "ns.row + delta", "next row: expected 2, got 0"),
    "background": ("if owner and queued", "if owner and button:IsShown() and queued", "hidden report: expected [SeedTests] balance=0, got nil"),
    "settled-report": ("C_Timer.After(0.1, function()\n                local balance = GetMoney()",
                       "local balance = GetMoney()\n            C_Timer.After(0.1, function()",
                       "reported settled balance: expected [SeedTests] balance=50, got [SeedTests] balance=150"),
    "report-burst": ("and queued ~= owner", "", "single burst report: expected 1, got 2"),
    "row-delay": ("self.binding == binding", "true", "late row icon: expected 134401, got 134400"),
    "overlap": ("if queued == owner then queued = nil end", "queued = nil", "one replacement burst: expected 1, got 2"),
    "replacement": ("owner == active", "active and owner.runId == active.runId", "stale reports: expected 0, got 1"),
    "resume": ("if CheckThat.ActiveRun(addon) then", "if false then", "restored fact: expected [SeedTests] restored=17, got nil"),
    "preview-reload": ("if SeedDB.previewBackup == nil then", "if not SeedDB.previewBackup then",
                       "original preview after reload: expected false, got true"),
    "preview-replaced": ("elseif SeedDB.previewBackup ~= nil then", 'elseif info.reason == "ended" then',
                         "preview after replacement: expected false, got true"),
    "item-switch": ("and name == ns.pendingItem then", "and ns.pendingItem then",
                    "latest item response: expected ready, got unavailable"),
    "combat-switch": ("ns.pendingUnit = unit", "ns.pendingUnit = ns.pendingUnit or unit",
                      "latest unit after combat: expected target, got pet"),
    "item-cache": ('name == ns.pendingItem then', 'name == ns.pendingItem and success then',
                   "failed item request: expected unavailable, got loading"),
    "pointer": ("self:IsMouseMotionFocus()", "self:IsMouseOver()", "hint beneath overlay: expected false, got true"),
    "menu-close": ('DropDownList1:HookScript("OnHide"', 'DropDownList1:HookScript("OnShow"',
                   "no premature close: expected 0, got 1"),
    "viewport": ("SeedDB.selected * 24", "(SeedDB.selected - 1) * 24", "restored offset: expected 192, got 168"),
    "recycled-row": ("ns.picked = row.item", "ns.picked = id", "rebound row click: expected 31, got 17"),
    "tooltip-lines": ('tip:AddLine("Selected item")', 'tip:SetText("Selected item")',
                      "appended tooltip line: expected true, got false"),
    "gear-clear": ('or "Empty")', 'or label:GetText())',
                   "removed item cleared: expected Empty, got 8182"),
    "skill-index": ("GetProfessionInfo(primary)", "GetProfessionInfo(1)",
                    "primary skill by index: expected Mining, got None"),
    "talent-preview": ("select(7, C_SpecializationInfo.GetSpecializationInfo(1))",
                       "select(9, C_SpecializationInfo.GetSpecializationInfo(1))",
                       "committed points: expected 2, got 1"),
    "bag-hole": ("if item and item.itemID == itemID then", "if not item then break end; if item and item.itemID == itemID then",
                 "stack after empty slot: expected 7, got 2"),
    "aura-page": ("until found or not token", "until true",
                  "buff on second page: expected Fortitude, got Missing"),
    "aura-unit": ('if unit ~= "player" then return end', '',
                  "player buff after target update: expected Fortitude, got Intellect"),
    "layout": ("8, -12", "8, 12", "top offset: expected -12, got 12"),
}


def counts_match(row, **expected):
    return all(type(row.get(key)) is int and row[key] == count for key, count in expected.items())


def clean_controls(summary, cases):
    """Recheck a controlled suite's HIGH rating against its underlying results."""
    import ct
    return (isinstance(summary, dict) and summary.get("level") == "HIGH" and counts_match(summary, passed=len(cases), failed=0, handledErrors=0)
            and summary.get("scenarios") == sorted(cases) and ct._pos(summary.get("interactions"))
            and all(summary.get(k) == [] for k in ("unmodeledStubs", "typedDefaults", "guessedKeys"))
            and not summary.get("chosenDefaults") and not summary.get("uiSourceErrors")
            and not summary.get("mockAnswers")
            and isinstance(summary.get("nilReads"), list) and isinstance(summary.get("freshSavedReads"), list)
            and set(summary["nilReads"]) <= set(summary["freshSavedReads"]))


def complete_seeds(stats):
    return bool(SEEDS and clean_controls(stats.get("confidence"), SEEDS)
                and stats.get("cases") == dict.fromkeys(SEEDS, "detected") and stats.get("missed") == []
                and counts_match(stats, expected=len(SEEDS), executed=len(SEEDS), detected=len(SEEDS)))


def verdict(control, rows, case, diagnostic, *, label=None):
    from verify_addon import supported_trace
    if control != "verified":
        return "invalid control"
    if len(rows) != 1 or rows[0].get("scenario") != case:
        return "missing or ambiguous"
    if rows[0]["ok"]:
        return "survived"
    if rows[0].get("failedCheck") != (label or diagnostic.split(":", 1)[0]):
        return "wrong diagnostic"
    if not rows[0]["detail"].endswith(": " + diagnostic):
        return "wrong diagnostic"
    return "detected" if supported_trace(rows[0].get("fidelity", {})) else "unsupported evidence"


ROW_FAULTS = {
    "wrong-row": ("RowCheckDB.selected = 12", "RowCheckDB.selected = 11", "last row selected: expected 12, got 11"),
    "missing-report": ('CheckThat.Report(addon, "version", 100)', '', "selection before reload.1: expected [RowCheck] version=100, got [RowCheck] selected=12"),
    "lost-save": ("RowCheckDB = RowCheckDB or {}", "RowCheckDB = {}", "stored selection: expected 12, got nil"),
    "lost-restore": ('CheckThat.Report(addon, "restored", RowCheckDB.selected or 0)', '', "background restore.1: expected [RowCheck] restored=12, got nil"),
    "wrong-scroll": ("selected and 192", "selected and 191", "restored offset: expected 192, got 191"),
    "wrong-label": ('L["Row 12 (selected)"]', 'L["Row 11 (selected)"]', "selection label: expected Row 12 (selected), got Row 11 (selected)"),
    "left-clip": ('content, "TOPLEFT", 4,', 'content, "TOPLEFT", i == 12 and -1 or 4,', "selected row inside viewport: expected true, got false"),
    "right-clip": ('content, "TOPLEFT", 4,', 'content, "TOPLEFT", i == 12 and 175 or 4,', "selected row inside viewport: expected true, got false"),
    "below-view": ("-(i - 1) * 24", "-i * 24", "selected row inside viewport: expected true, got false"),
    "stale-offset": ('"offset", math.floor(scroll:GetVerticalScroll() + 0.5)', '"offset", 0', "selection facts.3: expected [RowCheck] offset=192, got [RowCheck] offset=0"),
    "still-open": ("            panel:Hide()", "            panel:Show()", "view closed: expected false, got true"),
}


def complete_row_controls(results, *, diagnostic=False):
    allowed = ("detected", "default-dependent") if diagnostic else ("detected",)
    return bool(ROW_FAULTS and isinstance(results, dict) and results.keys() == ROW_FAULTS.keys()
                and all(value in allowed for value in results.values()))


def row_verdict(control, rows, diagnostic, label):
    from verify_addon import supported_trace
    result = verdict(control.get("status"), rows, "row.restore", diagnostic, label=label)
    clean = control.get("fidelity", {})
    if result not in ("detected", "unsupported evidence") or supported_trace(clean):
        return result
    # A matched failure can guide diagnosis only under the original assumptions.
    broken = rows[0].get("fidelity", {})
    defaults = ("chosenDefaults", "typedDefaults")
    for trace in (clean, broken):
        if not isinstance(trace, dict) or not supported_trace({k: v for k, v in trace.items() if k not in defaults}):
            return "unsupported evidence"
        if any(not isinstance(trace[k], list) or not trace[k] or
               not all(isinstance(v, str) and v for v in trace[k]) for k in defaults if k in trace):
            return "unsupported evidence"
    if any(not set(broken.get(k, ())).issubset(clean.get(k, ())) for k in defaults):
        return "unsupported evidence"
    return "default-dependent"


def author_faults(path, folder, required):
    """Select built-in mutations. No executable replacement comes from the file."""
    import mutate

    def unique(pairs):
        obj = dict(pairs)
        if len(obj) != len(pairs):
            raise ValueError("duplicate key in addon fault file")
        return obj

    with open(path, encoding="utf-8") as f:
        data = json.load(f, object_pairs_hook=unique)
    if (not isinstance(data, dict) or set(data) != {"format", "faults"}
            or type(data["format"]) is not int or data["format"] != 1
            or not isinstance(data["faults"], dict) or not data["faults"]):
        raise ValueError("expected format 1 and a nonempty faults object")
    selected = {}
    fields = {"file", "source", "operator", "scenario", "check", "diagnostic"}
    for name, fault in data["faults"].items():
        if (not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", name) or not isinstance(fault, dict)
                or set(fault) - {"clients"} != fields
                or not all(isinstance(fault[k], str) and fault[k].strip() for k in fields)):
            raise ValueError(f"invalid fields for addon fault {name!r}")
        clients = fault.get("clients", list(CLIENTS))
        if (not isinstance(clients, list) or not clients or any(c not in CLIENTS for c in clients)
                or len(set(clients)) != len(clients)):
            raise ValueError(f"{name} needs one or both clients without duplicates")
        for client in clients:
            case = required[client].get(fault["scenario"], [])
            if fault["check"] not in (case["checks"] if isinstance(case, dict) else case):
                raise ValueError(f"{name} needs a required scenario and check on {client}")
        try:
            mutation = mutate.selected_mutant(folder, fault["file"], fault["operator"], fault["source"])
        except ValueError as e:
            raise ValueError(f"addon fault {name}: {e}") from e
        selected[name] = dict(fault, clients=clients, mutation=mutation)
    return selected


def exercise_control(folder, client, required, clean, snapshot, sources):
    import ct
    # The level of the clean run, whatever CT_TEST_LEVEL says: a check that fails only at another level caught nothing.
    run = ct.addon_tests(folder, client=client, jobs=1, force_errors=True, check_scenarios=required,
                         static_snapshot=snapshot, require_ui_source=sources, level=clean.get("sharedLevel") or ct.default_level())
    if not clean["builds"].get(client) or run["builds"].get(client) != clean["builds"][client]:
        return "wrong build", []
    if client in sources and not ct._pos(run["uiSourceProviders"].get(client)):
        return "missing UI source", []
    if run["handledErrors"].get(client):
        return "handled error", []
    return None, run["results"]


def control_snapshots(directory, builds):
    """Use strict static snapshots only for the surface build they measured."""
    import ct
    paths = ct.addon_snapshots(directory, builds)
    for client, path in paths.items():
        with open(path, encoding="utf-8") as stream:
            snapshot = json.load(stream)["clients"][client]
        if snapshot["build"] != builds[client]:
            paths[client] = None
    return paths


def author_controls(folder, faults, required, clean, jobs, sources=()):
    import ct
    from verify_addon import supported_trace
    controls = {(r["client"], r["scenario"]): r for r in ct.scenario_report(clean, required)}
    tests = {(r["client"], r.get("scenario")): (r["file"], r["name"]) for r in clean["results"]}
    tasks = [(client, key) for key, fault in faults.items() for client in fault["clients"]]
    results = {client: {} for client in CLIENTS}
    with tempfile.TemporaryDirectory() as tmp:
        snapshots = control_snapshots(tmp, {client: clean["builds"].get(client) for client in CLIENTS})

        def exercise(task):
            client, key = task
            fault = faults[key]
            scenario = fault["scenario"]
            control = controls[client, scenario]
            if control["status"] != "verified" or not supported_trace(control.get("fidelity", {})):
                return "invalid control"
            with tempfile.TemporaryDirectory(dir=tmp) as work:
                # Mutants need writable copies even when the addon or toolkit is read-only.
                copy = shutil.copytree(folder, Path(work) / Path(folder).resolve().name, symlinks=True,
                                       copy_function=shutil.copyfile,
                                       ignore=shutil.ignore_patterns(".git", ".venv", "__pycache__"))
                mu = fault["mutation"]
                (copy / mu["file"]).write_bytes(mu["text"].encode("utf-8", errors="surrogateescape"))
                # Run the same suite as the baseline. Filtering can remove setup or hide a loader failure.
                error, rows = exercise_control(copy, client, required, clean, snapshots[client], sources)
                if error:
                    return error
                if any(not row["ok"] and not row.get("failedCheck") for row in rows):
                    return "test error"
                target = [r for r in rows if r.get("scenario") == scenario]
                if len(target) != 1 or (target[0]["file"], target[0]["name"]) != tests[client, scenario]:
                    return "missing or ambiguous"
                return verdict("verified", target, scenario, fault["diagnostic"], label=fault["check"])

        with concurrent.futures.ThreadPoolExecutor(ct.test_workers(jobs, tasks, {c for c, _ in tasks})) as pool:
            for (client, key), status in zip(tasks, pool.map(exercise, tasks)):
                results[client][key] = status
    return results


def row_controls(required, clean, jobs, sources=(), *, folder=None):
    """Exercise the submitted pilot in temporary copies without player records."""
    import ct
    folder = Path(folder) if folder is not None else Path(ROOT) / "examples" / "RowCheck"
    if (folder / "Core.lua").is_symlink() or not (folder / "Core.lua").is_file():
        raise ValueError("RowCheck fault checks require a regular Core.lua")
    scenario = "row.restore"
    controls = {r["client"]: r for r in ct.scenario_report(clean, required) if r["scenario"] == scenario}
    results = {client: {} for client in CLIENTS}
    original = (folder / "Core.lua").read_text(encoding="utf-8")
    with tempfile.TemporaryDirectory() as tmp:
        snapshots = control_snapshots(tmp, {client: clean["builds"].get(client) for client in CLIENTS})
        tasks = []
        for name, (before, after, diagnostic) in ROW_FAULTS.items():
            if original.count(before) != 1:
                raise ValueError("stale pilot fault for " + name)
            mutant = shutil.copytree(folder, Path(tmp) / name / "RowCheck", symlinks=True,
                                     copy_function=shutil.copyfile)
            (mutant / "Core.lua").write_text(original.replace(before, after), encoding="utf-8")
            tasks.extend((client, name, mutant, diagnostic) for client in CLIENTS)

        def exercise(task):
            client, _, mutant, diagnostic = task
            case = required[client].get(scenario)
            label = diagnostic.split(":", 1)[0].split(".", 1)[0]
            if not isinstance(case, dict) or label not in case["checks"]:
                return "missing check"
            error, rows = exercise_control(mutant, client, required, clean, snapshots[client], sources)
            return error or row_verdict(controls.get(client, {}), rows, diagnostic, label)

        with concurrent.futures.ThreadPoolExecutor(ct.test_workers(jobs, tasks, CLIENTS)) as pool:
            for (client, name, _, _), status in zip(tasks, pool.map(exercise, tasks)):
                results[client][name] = status
    return results


SEED_CACHE_FORMAT = 1
SEED_CACHE_KEEP = 5

def seed_cache_key(sources, pins):
    """Everything a seeded run depends on: the interpreter, the source selection and the toolkit's own bytes."""
    luajit = os.path.realpath(shutil.which("luajit"))
    stat = os.stat(luajit)
    head = [SEED_CACHE_FORMAT, luajit, stat.st_size, stat.st_mtime_ns,
            subprocess.check_output([luajit, "-v"], stderr=subprocess.STDOUT).decode(errors="replace"), sys.platform,
            sorted(sources), pins, sorted((k, v) for k, v in os.environ.items() if k.startswith("LUA_") or k == "CT_CALIBRATION_LOG")]
    digest = hashlib.sha256(json.dumps(head, sort_keys=True, default=repr).encode())

    def fail(error):
        raise error
    for top in ("tools", "tests", "CheckThat"):
        for folder, dirs, files in os.walk(os.path.join(ROOT, top), onerror=fail):
            dirs[:] = sorted(d for d in dirs if d not in ("__pycache__", ".git"))
            for name in sorted(files):
                if name.endswith(".pyc") or name in (".DS_Store", ".git"):
                    continue
                path = os.path.join(folder, name)
                with open(path, "rb") as f:
                    data = f.read()
                digest.update(("%s\0%d\0" % (os.path.relpath(path, ROOT).replace(os.sep, "/"), len(data))).encode())
                digest.update(data)
    return digest.hexdigest()

def passing_seeds(report):
    try:
        return report["ok"] is True and all(complete_seeds(report["clients"][c]) for c in CLIENTS)
    except (AttributeError, KeyError, TypeError):
        return False

def store_seeds(path, report):
    temp = None
    try:
        text = json.dumps(report)
        if json.loads(text) != report:
            return
        path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile("w", dir=path.parent, suffix=".tmp", delete=False) as temp:  # mode 0600
            temp.write(text)
        os.replace(temp.name, path)
        for old in sorted(path.parent.glob("*.json"), key=lambda p: p.stat().st_mtime_ns)[:-SEED_CACHE_KEEP]:
            old.unlink(missing_ok=True)
    except (OSError, TypeError, ValueError):
        # A cache that cannot be written never fails the command.
        if temp is not None:
            Path(temp.name).unlink(missing_ok=True)

def cached_seeded_report(jobs, sources=(), pins=None):
    """seeded_report, reusing a passing result for this exact toolkit, interpreter and source pins."""
    def key():
        # Only the pins identify which UI source commit a run read.
        if sources and not pins:
            return None
        try:
            return seed_cache_key(sources, pins)
        except (OSError, TypeError, ValueError, subprocess.SubprocessError):
            return None

    before = key()
    if before is None:
        return seeded_report(jobs, sources=sources)
    try:
        path = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "checkthat/seeded" / (before + ".json")
    except RuntimeError:  # no home directory
        return seeded_report(jobs, sources=sources)
    if os.environ.get("CT_FRESH_CONTROLS") != "1":
        try:
            report = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError, RecursionError):
            report = None
        if passing_seeds(report):
            print("controls: reused a passing toolkit self-test for this exact toolkit (CT_FRESH_CONTROLS=1 reruns it)",
                  file=sys.stderr)
            return report
    report = seeded_report(jobs, sources=sources)
    if passing_seeds(report) and key() == before:
        store_seeds(path, report)
    return report

def seeded_report(jobs, sources=(), local=()):
    """Run both clients. Opt in to configured UI source by client name."""
    import ct
    sources = frozenset(sources)
    # The Lua runner reads these paths from its environment, relative to each addon.
    saved = {var: os.environ.get(var) for var, _ in ct.UI_SOURCE_VARS}
    try:
        for var, client in ct.UI_SOURCE_VARS:
            if client in sources and saved[var]:
                os.environ[var] = os.path.realpath(saved[var])
            else:
                os.environ.pop(var, None)
        return _seeded_report(jobs, sources, local)
    finally:
        for var, value in saved.items():
            if value is None:
                os.environ.pop(var, None)
            else:
                os.environ[var] = value


def _seeded_report(jobs, sources, local):
    import ct
    from verify_addon import supported_trace
    clients = CLIENTS
    load = {"event": "ADDON_LOADED", "source": "simulator"}
    bag = {"event": "BAG_UPDATE", "source": "injected"}
    money = {"event": "PLAYER_MONEY", "source": "simulator"}
    item = {"event": "ITEM_DATA_LOAD_RESULT", "source": "simulator"}
    regen = {"event": "PLAYER_REGEN_ENABLED", "source": "simulator"}
    sequences = {"power-cap": [{"event": event, "source": "simulator"} for event in ("UNIT_POWER_UPDATE", "UNIT_MAXPOWER")],
                 "item-cache": [item], "item-switch": [item, item], "combat-switch": [regen, regen],
                 "migration": [load, load], "viewport": [load, load], "events": [bag],
                 "combat": [bag, regen],
                 "server": [money, money], "settled-report": [money, bag, money],
                 "background": [bag], "report-burst": [bag, bag, bag],
                 "overlap": [bag, bag, bag], "disabled": [load, load],
                 "replacement": [bag, bag], "resume": [load, load],
                 "preview-reload": [load, load], "preview-replaced": [load]}
    cases = {}
    for key, (_, _, diagnostic) in SEEDS.items():
        checks = [diagnostic.split(":")[0]]
        cases[key] = {"checks": checks, "eventSequence": sequences[key]} if key in sequences else checks
    cases["power-cap"]["checks"].extend(["initial power and capacity", "power after spending"])
    cases["search-result"].extend(["typed query", "fast search result"])
    cases["search-enter"].extend(["previous search result", "no implicit submission", "search focus released"])
    cases["item-switch"]["checks"].extend(["new item selected", "new item pending", "new item settled"])
    cases["combat-switch"]["checks"].extend(["protected unit button", "unit unchanged in combat", "deferred unit cleared", "no stale unit replay"])
    cases["item-cache"]["checks"].extend(["pending item request", "failed item no longer pending", "item event count",
                                          "first item event", "item load failure", "second item event", "item info failure"])
    cases["recycled-row"].extend(["button belongs to panel", "initial row click", "rebound row label"])
    cases["tooltip-lines"].extend(["cached item title", "preserved item title", "tooltip annotation"])
    cases["menu-close"].extend(["menu opened", "close callback", "one close per opening"])
    cases["viewport"]["checks"].extend(["initial list offset", "last row selected", "persisted selection", "list range"])
    cases["pointer"].extend(["hint outside button", "hint over exposed button", "hint restored over button"])
    cases["settled-report"]["checks"].extend(["balance before settlement", "no pending balance report",
                                               "balance after settlement", "single balance report"])
    cases["report-burst"]["checks"].extend(["burst deferred", "burst fact", "next burst delivered"])
    cases["row-delay"].extend(["new row icon", "current row text"])
    cases["background"]["checks"].extend(["no early report", "single hidden report"])
    cases["overlap"]["checks"].extend(["old callback silent", "replacement burst fact"])
    cases["disabled"]["checks"].extend(["initial setting", "setting disabled"])
    cases["replacement"]["checks"].extend(["new run report", "single new run report"])
    cases["resume"]["checks"].extend(["no initial report", "single restored fact"])
    cases["preview-reload"]["checks"].extend(["preview active", "preview resumed", "preview backup cleared"])
    cases["preview-replaced"]["checks"].extend(["preview before replacement", "replacement backup cleared"])
    for case, event, count, extra in (
        ("gear-clear", "PLAYER_EQUIPMENT_CHANGED", 3, ["equipped item", "unrelated slot ignored"]),
        ("skill-index", "SKILL_LINES_CHANGED", 2, ["unlearned primary cleared"]),
        ("talent-preview", "PLAYER_TALENT_UPDATE", 2, ["applied points"]),
        ("bag-hole", "BAG_UPDATE_DELAYED", 2, ["cleared bag count"]),
        ("aura-page", "UNIT_AURA", 2, ["paged buff cleared"]),
        ("aura-unit", "UNIT_AURA", 4, ["expired player buff cleared"]),
    ):
        cases[case] = {"checks": cases[case] + extra, "eventSequence": [{"event": event, "source": "simulator"}] * count}
    required = {c: cases for c in clients}
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp) / "AddOns"
        shutil.copytree(Path(ROOT) / "tests/fixtures/Seeded", root, copy_function=shutil.copyfile)
        folder = root / "SeedTests"
        core = folder / "Core.lua"
        original = core.read_text(encoding="utf-8")
        builds = {c: json.loads((Path(ct.ROOT) / "tools/clients" / (c + ".json")).read_text(encoding="utf-8"))["build"]
                  for c in clients}
        snapshots = control_snapshots(tmp, builds)
        surfaces = ct.prepare_surfaces(tmp, clients)
        def baseline(client):
            return ct.addon_tests(folder, client=client, jobs=1, check_scenarios=required, force_errors=True,
                                  require_ui_source=sources, static_snapshot=snapshots[client], surfaces=surfaces, level=9)

        with concurrent.futures.ThreadPoolExecutor(ct.test_workers(jobs, clients, clients)) as pool:
            clean = dict(zip(clients, pool.map(baseline, clients)))
        controls = {(r["client"], r["scenario"]): r["status"] if supported_trace(r.get("fidelity", {})) else "unsupported"
                    for c in clients for r in ct.scenario_report(clean[c], {c: cases})}
        loaded_controls = {c: clean[c].get("uiSourceProviders", {}).get(c, 0) for c in clients}
        confidence = {c: ct.confidence_report(clean[c])[c] for c in clients}
        report = {"ok": all(clean[c]["builds"].get(c) == builds[c] and all(r["ok"] for r in clean[c]["results"])
                            for c in clients), "clients": {}, "local": []}
        for c in clients:
            report["clients"][c] = {"source": "enabled" if c in sources else "skipped",
                                     "build": clean[c]["builds"].get(c), "confidence": confidence.get(c),
                                     "expected": len(SEEDS), "executed": 0, "detected": 0, "missed": [], "cases": {}}
        # Finish all edits before launching workers. Each client sees only its assigned fault.
        tasks = []
        for case, (before, after, diagnostic) in SEEDS.items():
            if original.count(before) != 1:
                raise ValueError("stale seed for " + case)
            mutant = shutil.copytree(root, Path(tmp) / case) / "SeedTests"
            (mutant / "Core.lua").write_text(original.replace(before, after), encoding="utf-8")
            tasks.extend((case, c, mutant, diagnostic) for c in clients)

        def exercise(task):
            case, client, mutant, _ = task
            run = ct.addon_tests(mutant, client=client, name=case, exact_name=True, jobs=1, force_errors=True,
                                 check_scenarios={client: {case: []}}, static_snapshot=snapshots[client],
                                 require_ui_source=sources, surfaces=surfaces, level=9)
            return ([r for r in run["results"] if r["client"] == client],
                    run.get("uiSourceProviders", {}).get(client, 0), run["builds"].get(client))

        with concurrent.futures.ThreadPoolExecutor(ct.test_workers(jobs, tasks, clients)) as pool:
            for (case, c, _, diagnostic), (rows, providers, build) in zip(tasks, pool.map(exercise, tasks)):
                stats = report["clients"][c]
                if build != builds[c] or stats["build"] != builds[c]:
                    status = "wrong build"
                elif c in sources and (loaded_controls.get(c, 0) < 1 or providers < 1):
                    stats["source"] = "missing"
                    status = "missing UI source"
                else:
                    status = verdict(controls[c, case], rows, case, diagnostic)
                stats["cases"][case] = status
                stats["executed"] += int(len(rows) == 1 and rows[0].get("scenario") == case)
                if status == "detected":
                    stats["detected"] += 1
                else:
                    stats["missed"].append(case)
                    report["ok"] = False
    report["ok"] = report["ok"] and all(complete_seeds(report["clients"][c]) for c in clients)
    for addon in local:
        run = ct.addon_tests(addon, jobs=jobs, fail_on_error=True)
        summary = ct.confidence_report(run)
        report["local"].append({"addon": os.path.basename(os.path.realpath(addon)), "clients": summary})
        if not summary or any(not row["passed"] or row["failed"] or row["handledErrors"] for row in summary.values()):
            report["ok"] = False
    return report


def cmd_seeded(args):
    import ct
    sources = []
    if args.ui_source:
        ct.load_env()
        for var, client in ct.UI_SOURCE_VARS:
            if os.environ.get(var):
                os.environ[var] = os.path.realpath(os.environ[var])
                sources.append(client)
        if not sources:
            raise ValueError("--ui-source needs CT_UI_SOURCE_ERA or CT_UI_SOURCE_FOREVER")
        check = subprocess.run(["luajit", "tests/run.lua", "test_level9_uisource", "configured UI source"],
                               cwd=ROOT, env=dict(os.environ, CT_UI_SOURCE_ALLOW_TESTS="1"), stdout=sys.stderr)
        if check.returncode:
            raise ValueError("UI source installation check failed")
    report = seeded_report(args.jobs, sources, args.local)
    print(json.dumps(report, indent=2, sort_keys=True))
    return 0 if report["ok"] else 1


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("fetch", help="download the pinned corpus to build/corpus")
    s = sub.add_parser("scan", help="rank game names by use")
    s.add_argument("--local", action="append", help="an AddOns folder to scan instead of the corpus (each folder a family)")
    s.add_argument("--out", help="output path (default tools/clients/usage.json; build/usage-local.json with --local)")
    seeded = sub.add_parser("seeded", help="run controlled defects on both clients")
    seeded.add_argument("--jobs", type=int, help="parallel test processes (default: available CPUs up to 8)")
    seeded.add_argument("--local", action="append", default=[], help="also execute a trusted addon folder and its tests")
    seeded.add_argument("--ui-source", action="store_true", help="use configured client UI sources")
    args = p.parse_args(argv)
    if args.cmd == "seeded":
        try:
            return cmd_seeded(args)
        except (ValueError, OSError) as exc:
            p.error(str(exc))
    return {"fetch": cmd_fetch, "scan": cmd_scan}[args.cmd](args)


if __name__ == "__main__":
    sys.exit(main())
