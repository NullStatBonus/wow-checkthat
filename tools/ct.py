#!/usr/bin/env python3
"""CT plan tooling: validate, compile, decode, from-md, collect, census, report.

Needs PyYAML and jsonschema (see requirements.txt). Run via .venv/bin/python tools/ct.py.
"""
import argparse, base64, collections, contextlib, copy, glob, hashlib, importlib.util, io, json, math, operator, os, re, shlex, shutil, subprocess, sys, tempfile, textwrap, threading, time, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:  # python -I leaves out the script's own folder
    sys.path.append(HERE)
import slots  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCHEMA = os.path.join(ROOT, "schema", "test-plan.schema.json")
SCHEMA_V2 = os.path.join(ROOT, "schema", "test-plan-v2.schema.json")
PREFIX = "!CT1!"
SLASH = {
    "CheckThat": ["/ct", "/checkthat"],
    "KeepThat": ["/kt", "/keepthat"],
    "DontDoThat": ["/ddt", "/dontdothat"],
    "ClosestVendor": ["/cvn", "/closestvendor"],
}
BUILTIN = ["/reload", "/reloadui"]
LOGS = {
    "CheckThat": {"debug": {"global": "CheckThatDB", "path": "global.log.entries", "format": "entries", "cap": 300}},
    "KeepThat": {"debug": {"global": "KeepThatDB", "path": "global.log", "format": "strings", "cap": 300}},
    "DontDoThat": {"debug": {"global": "DontDoThatDB", "path": "global.log.entries", "format": "entries", "cap": 500}},
    "ClosestVendor": {"debug": {"global": "ClosestVendorCharDB", "path": "log.entries", "format": "entries", "cap": 300}},
}
ADDON_GLOBAL = {"KeepThat": "KeepThat", "DontDoThat": "DontDoThat", "ClosestVendor": "ClosestVendor"}


def load_yaml(path):
    import yaml
    class PlanLoader(yaml.SafeLoader):
        def construct_mapping(self, node, deep=False):
            seen = set()
            for key_node, _ in node.value:
                if key_node.tag == "tag:yaml.org,2002:merge":
                    key = "<<"
                else:
                    key = self.construct_object(key_node, deep=deep)
                if key in seen:
                    raise ValueError("duplicate plan key %r at line %d" % (key, key_node.start_mark.line + 1))
                seen.add(key)
            return super().construct_mapping(node, deep=deep)

    with open(path, encoding="utf-8") as f:
        return yaml.load(f, Loader=PlanLoader)


# A command prefix a plan may add for its addon (#244): one word after the slash, never one of DENY, never another known addon's.
# Mirrors Plan.COMMAND, Plan.DENY and Plan.CommandProblem in CheckThat/Model/Plan.lua (a test compares DENY).
COMMAND = re.compile(r"^/\w+$")
COMMANDS_MAX = 8
DENY = {"/run", "/script", "/dump", "/console", "/reload", "/reloadui", "/eventtrace", "/etrace", "/framestack", "/fstack", "/tinspect",
        "/tableinspect", "/api", "/macro", "/logout", "/quit", "/exit", "/camp"}

def command_problem(cmd, addon):
    """Why cmd cannot be one of addon's plan commands, or None."""
    if not isinstance(cmd, str) or not COMMAND.match(cmd) or not cmd.isascii():
        return "not one word after a slash"
    cmd = cmd.lower()
    if cmd in DENY:
        return "a command CheckThat never adds"
    for owner, cmds in SLASH.items():
        if owner != addon and cmd in cmds:
            return "a command of %s" % owner
    return None

def plan_commands(plan):
    """The plan's own command prefixes that are well formed, lower case."""
    return {c.lower() for c in plan.get("commands") or [] if not command_problem(c, plan.get("addon"))}

def macro_allowed(text, addon, extra=()):
    if not isinstance(text, str) or not text or len(text.encode("utf-8")) > 255:
        return False
    allow = set(SLASH.get(addon, [])) | set(extra) | set(BUILTIN) | {"/console"}
    for line in text.split("\n"):
        if not line:
            continue
        m = re.match(r"^(/\S+)", line)
        if not m or m.group(1).lower() not in allow:
            return False
        if m.group(1).lower() == "/console" and not re.match(r"^/console\s+scripterrors\s+[01]\s*$", line, re.I):
            return False
    return True


ID = re.compile(r"^[a-z0-9][a-z0-9._-]*$")
TYPES = ("number", "boolean", "string")


def is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


# A plan pattern is a Lua 5.1 pattern of up to 200 characters. string.find raises on a malformed one, so one that Lua cannot read is
# refused. pattern_problem mirrors Plan.PatternProblem in CheckThat/Model/Plan.lua, reason text included
# (tests/fixtures/parity-patterns.json holds the cases both read). Lua works on bytes, so this does too.
PATTERN_MAX = 200   # CheckThat/Model/Plan.lua Plan.PATTERN_MAX


def _set_end(p, i):
    """p[i] is [: the index after the closing ], or None when it is missing. Like Lua, a ] first is a member."""
    n = len(p)
    i += 1
    if p[i:i + 1] == b"^":
        i += 1
    while True:
        if i >= n:
            return None
        c = p[i]
        i += 1
        if c == 37 and i < n:
            i += 1
        if p[i:i + 1] == b"]":
            return i + 1


def _pattern_error(p):
    """Why Lua would raise on the pattern bytes p, or None."""
    if not any(c in p for c in b"^$*+?.([%-"):
        return None   # no special character: string.find searches for the text, whatever it is
    n, i = len(p), 0
    caps, closed, stack = 0, {}, []
    if p[:1] == b"^":
        i = 1
    while i < n:
        c, last = p[i:i + 1], None
        if c == b"(":
            if caps >= 32:
                return "pattern has too many captures"
            caps += 1; closed[caps] = False; stack.append(caps)
            i += 1
        elif c == b")":
            if not stack:
                return "pattern closes a capture it did not open"
            closed[stack.pop()] = True
            i += 1
        elif c == b"$" and i == n - 1:
            i += 1
        elif c == b"%":
            d = p[i + 1:i + 2]
            if d == b"":
                return "pattern ends with a lone %"
            if d == b"b":
                if i + 3 >= n:
                    return "pattern has %b without its two characters"
                i += 4
            elif d == b"f":
                if p[i + 2:i + 3] != b"[":
                    return "pattern has %f without a set after it"
                e = _set_end(p, i + 2)
                if e is None:
                    return "pattern has a set with no closing ]"
                i = e
            elif d.isdigit():
                k = int(d)
                if k == 0 or k > caps or not closed[k]:
                    return "pattern names a capture that is not closed"
                i += 2
            else:
                last = i + 1
        elif c == b"[":
            e = _set_end(p, i)
            if e is None:
                return "pattern has a set with no closing ]"
            last = e - 1
        else:
            last = i
        if last is not None:
            if p[last + 1:last + 2] in (b"*", b"+", b"-", b"?"):
                last += 1
            i = last + 1
    if stack:
        return "pattern opens a capture it does not close"
    return None


def pattern_problem(p):
    """None when this is a Lua pattern string.find can run, else why not (a phrase that starts with "pattern")."""
    if not isinstance(p, str):
        return "pattern must be text"
    raw = p.encode("utf-8")
    if len(raw) > PATTERN_MAX:
        return "pattern is longer than %d characters" % PATTERN_MAX
    if b"\0" in raw:
        return "pattern has a NUL byte; write %z"   # Lua 5.1 ends a pattern at a NUL
    return _pattern_error(raw)


def check_op(a, sid, errs):
    """Value shapes for an operator (mirror of checkOp in CheckThat/Model/Plan.lua)."""
    op, v = a.get("op"), a.get("value")
    if op == "between":
        if not (isinstance(v, list) and len(v) == 2 and all(is_num(x) for x in v) and v[0] <= v[1]):
            errs.append("%s: between needs a value of two numbers, low then high" % sid)
    elif op == "in":
        if not (isinstance(v, list) and v):
            errs.append("%s: in needs a value that is a list" % sid)
    elif op == "approx":
        if not is_num(v):
            errs.append("%s: approx needs a number value" % sid)
        if not (is_num(a.get("tolerance")) and a["tolerance"] >= 0):
            errs.append("%s: approx needs a tolerance of zero or more" % sid)
    elif op == "type":
        if v not in TYPES:
            errs.append("%s: type needs number, boolean or string" % sid)
    elif op == "matches":
        if not (isinstance(v, str) and 0 < len(v) <= 200):
            errs.append("%s: matches needs a pattern of up to 200 characters" % sid)
        elif pattern_problem(v):
            errs.append("%s: matches %s" % (sid, pattern_problem(v)))
    elif op in ("ge", "le"):
        if not is_num(v):
            errs.append("%s: %s needs a number value" % (sid, op))
    if "tolerance" in a and op != "approx":
        errs.append("%s: tolerance belongs to approx" % sid)


def check_matcher(m, sid, what, errs):
    """One of equals, contains, pattern, and a pattern Lua can read (mirror of checkMatcher in Plan.lua)."""
    if sum(k in m for k in ("equals", "contains", "pattern")) != 1:
        errs.append("%s: %s needs exactly one of equals, contains, pattern" % (sid, what))
    if isinstance(m.get("pattern"), str) and pattern_problem(m["pattern"]):
        errs.append("%s: %s" % (sid, pattern_problem(m["pattern"])))


def null_paths(obj, path=""):
    """The paths of every null in obj. The game's JSON reader refuses null, so a plan that holds one cannot be imported."""
    if obj is None:
        return [path or "<root>"]
    out = []
    if isinstance(obj, dict):
        for k, v in obj.items():
            out += null_paths(v, "%s/%s" % (path, k) if path else str(k))
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            out += null_paths(v, "%s/%d" % (path, i) if path else str(i))
    return out


def check_covers(box, where, requirements, errs):
    for name in box.get("covers", []):
        if requirements is None:
            errs.append("%s: covers needs the addon's openspec/specs folder to check %r (pass --specs)" % (where, name)); break
        if name not in requirements:
            errs.append("%s: covers %r matches no requirement heading" % (where, name))

REQ_HEAD = re.compile(r"^### Requirement:[ \t]*(.+?)[ \t]*$", re.M)

def requirement_names(specs):
    """{requirement name: spec file} for each `### Requirement:` heading under specs/*/spec.md."""
    out = {}
    for p in sorted(glob.glob(os.path.join(specs, "*", "spec.md"))):
        with open(p, encoding="utf-8") as f:
            for m in REQ_HEAD.finditer(f.read()):
                out.setdefault(m.group(1), p)
    return out

def find_specs(path):
    """The nearest openspec/specs folder above the plan file, or None."""
    d = os.path.dirname(os.path.abspath(path))
    while True:
        c = os.path.join(d, "openspec", "specs")
        if os.path.isdir(c):
            return c
        up = os.path.dirname(d)
        if up == d:
            return None
        d = up

def plan_requirements(plan, path, specs=None):
    """The requirement names to check covers against, or None when the plan has no covers (nothing to check) or no specs folder is known."""
    specs = specs or find_specs(path)
    return set(requirement_names(specs)) if specs and os.path.isdir(specs) else None

def check_count(a, sid, errs):
    c = a.get("count")
    if c is None:
        return
    if "exactly" in c and ("min" in c or "max" in c):
        errs.append("%s: count exactly cannot combine with min or max" % sid)
    if "min" in c and "max" in c and c["min"] > c["max"]:
        errs.append("%s: count min is above max" % sid)
    if a.get("absent"):
        errs.append("%s: count cannot combine with absent" % sid)
    return


def expand_cases(plan):
    """Return a copy with each step that has cases replaced by one step per case ({{name}} filled in)."""
    out = copy.deepcopy(plan)
    for sec in out.get("sections", []):
        steps = []
        for st in sec.get("steps", []):
            cases = st.pop("cases", None)
            if cases is None:
                steps.append(st)
                continue
            seen = set()
            for case in cases:
                if case["id"] in seen:
                    raise ValueError("step %s: duplicate case id %s" % (st["id"], case["id"]))
                seen.add(case["id"])

                def fill(v):
                    if isinstance(v, str):
                        whole = re.fullmatch(r"\{\{([A-Za-z0-9_-]+)\}\}", v)
                        if whole and whole.group(1) in case["vars"]:
                            return case["vars"][whole.group(1)]  # a value that is only a placeholder keeps its type
                        def sub(m):
                            if m.group(1) not in case["vars"]:
                                raise ValueError("step %s case %s: no var for {{%s}}" % (st["id"], case["id"], m.group(1)))
                            return str(case["vars"][m.group(1)])
                        return re.sub(r"\{\{([A-Za-z0-9_-]+)\}\}", sub, v)
                    if isinstance(v, list):
                        return [fill(x) for x in v]
                    if isinstance(v, dict):
                        return {k: fill(x) for k, x in v.items()}
                    return v
                new = fill(copy.deepcopy(st))
                new["id"] = "%s.%s" % (st["id"], case["id"])
                steps.append(new)
        sec["steps"] = steps
    return out


# Plan revisions (#245). PLAN_REV is the highest revision this ct.py writes and reads; it equals Plan.REV in CheckThat/Model/Plan.lua (a test
# checks). Revision 1 is the plan format as of 0.21.0. Each addition to the plan format raises both and adds a rule here: (revision, what, test),
# where test(plan) is true when the plan uses the addition. compile writes "needs" from the rules, so an older CheckThat refuses the plan
# with "needs a newer CheckThat" instead of skipping a check it does not know.
def _uses_within(plan):
    """True when a log-sequence item of the plan gives within, the plan format addition of revision 3."""
    for sec in plan.get("sections") or []:
        for st in sec.get("steps") or []:
            for a in st.get("assertions") or []:
                if isinstance(a, dict) and a.get("kind") == "log-sequence":
                    for m in a.get("sequence") or []:
                        if isinstance(m, dict) and "within" in m:
                            return True
    return False


def _uses_new_probes(plan):
    """True when a state check of the plan reads money, bag-free-slots, item-count or frame-text, the probes of revision 3 (#67)."""
    for sec in plan.get("sections") or []:
        for st in sec.get("steps") or []:
            for a in st.get("assertions") or []:
                if isinstance(a, dict) and a.get("kind") == "state" and a.get("probe") in ("money", "bag-free-slots", "item-count", "frame-text"):
                    return True
    return False


def _assertions(plan):
    for sec in plan.get("sections") or []:
        for st in sec.get("steps") or []:
            for a in st.get("assertions") or []:
                if isinstance(a, dict):
                    yield st, a


def _uses_rev4_probes(plan):
    """True when a state check of the plan reads bind-location or in-combat, the probes of revision 4 (#67)."""
    return any(a.get("kind") == "state" and a.get("probe") in ("bind-location", "in-combat") for _, a in _assertions(plan))


def _uses_player_call(plan):
    """True when a step that is not auto names a call, which revision 4 allows (#225)."""
    return any(isinstance(st, dict) and "call" in st and st.get("auto") is not True
               for sec in plan.get("sections") or [] for st in sec.get("steps") or [])


def _uses_capture(plan):
    """True when a check of the plan captures a value for a later step (#225)."""
    return any("capture" in a for _, a in _assertions(plan))


def _uses_one_item_list(plan):
    for sec in plan.get("sections") or []:
        for st in sec.get("steps") or []:
            act = st.get("action") or {}
            if isinstance(act.get("text"), list) and len(act["text"]) == 1:
                return True
            if isinstance(st.get("expect"), list) and len(st["expect"]) == 1:
                return True
    return False


def _uses_background(plan):
    return any(st.get("background") for sec in plan.get("sections") or [] for st in sec.get("steps") or [])

def waits_for_background_end(assertion):
    count = assertion.get("count") or {}
    return not assertion.get("diagnostic") and (
        assertion.get("absent") or (assertion["kind"] == "fact" and assertion.get("op") == "missing")
        or "exactly" in count or "max" in count)


REV5_PROBES = {"frame-rect", "frame-overlap", "frame-alpha", "frame-strata", "frame-texture", "frame-enabled", "cvar-value", "tooltip-line", "is-secure"}


def _uses_rev5_probes(plan):
    return any(a.get("kind") == "state" and a.get("probe") in REV5_PROBES for _, a in _assertions(plan))


def _uses_suite(plan):
    return any("suite" in st for sec in plan.get("sections") or [] for st in sec.get("steps") or [])


def _uses_snapshot(plan):
    return any(a.get("kind") == "snapshot" for _, a in _assertions(plan))


# resultPause needs no revision: an older CheckThat ignores it and pauses as always, so no check is skipped.
PLAN_REV = 6
PLAN_NEEDS = [(2, "commands", lambda p: "commands" in p), (3, "within", _uses_within), (3, "the money, bag-free-slots, item-count or frame-text probe", _uses_new_probes),
              (4, "the bind-location or in-combat probe", _uses_rev4_probes), (4, "a call on a step that is not auto", _uses_player_call),
              (4, "capture", _uses_capture),
              (5, "a one-item action or expect list", _uses_one_item_list),
              (5, "background steps", _uses_background),
              (5, "a Plan.REV 5 read-only probe", _uses_rev5_probes),
              (5, "step.suite", _uses_suite),
              (5, "snapshot assertions", _uses_snapshot),
              (6, "visual requirements", lambda p: p.get("ct") == 2)]

# Values carried from one step to a later one (#225): the same rules as checkCaptures in CheckThat/Model/Plan.lua.
CAPTURE_NAME, CAPTURE_MAX, CAPTURE_LEN = re.compile(r"[A-Za-z][A-Za-z0-9_]*"), 32, 80   # CAPTURE_LEN: Plan.CAPTURE_LEN, the longest kept value
PLACEHOLDER = re.compile(r"\{([A-Za-z0-9_]+)\}")

def capture_texts(a):
    """Each text of a check that may read a capture as {name}: equals, contains, pattern (also of sequence items) and a value."""
    boxes = [a] + [m for m in (a.get("sequence") or []) if isinstance(m, dict)]
    for b in boxes:
        for k in ("equals", "contains", "pattern"):
            if isinstance(b.get(k), str):
                yield b[k]
    v = a.get("value")
    for x in (v if isinstance(v, list) else [v]):
        if isinstance(x, str):
            yield x

def plan_captures(plan):
    """The set of names the plan's checks capture."""
    return {a["capture"] for _, a in _assertions(plan) if isinstance(a.get("capture"), str)}

def check_captures(plan, errs):
    """A capture is a name on a log check with a pattern, named once, and only a later step reads it."""
    at, steps = {}, [st for sec in plan.get("sections") or [] for st in sec.get("steps") or []]
    for i, st in enumerate(steps):
        for a in st.get("assertions") or []:
            if "capture" not in a:
                continue
            c = a["capture"]
            if not (isinstance(c, str) and len(c) <= CAPTURE_MAX and CAPTURE_NAME.fullmatch(c)):
                errs.append("%s: capture must be a name: a letter, then letters, digits or _, at most %d" % (st["id"], CAPTURE_MAX))
            if a.get("kind") != "log" or not isinstance(a.get("pattern"), str) or a.get("absent") or "count" in a:
                errs.append("%s: capture needs a log check with a pattern, not absent and with no count" % st["id"])
            if isinstance(c, str):
                if c in at:
                    errs.append("%s: capture %s is named twice in the plan" % (st["id"], c))
                else:
                    at[c] = i
    if not at:
        return
    def longest(p):
        """How many bytes a pattern can take once each {name} the plan captures holds its longest value, escaped (two bytes each)."""
        return len(p.encode("utf-8")) - sum(len(m.group(0)) - 2 * CAPTURE_LEN for m in PLACEHOLDER.finditer(p) if m.group(1) in at)   # bytes, as the game counts (#347)
    for st in steps:
        for a in st.get("assertions") or []:
            pats = [a["pattern"]] if isinstance(a.get("pattern"), str) else []
            pats += [m["pattern"] for m in (a.get("sequence") or []) if isinstance(m, dict) and isinstance(m.get("pattern"), str)]
            if a.get("op") == "matches" and isinstance(a.get("value"), str):
                pats.append(a["value"])
            if any(longest(p) > PATTERN_MAX for p in pats):
                errs.append("%s: a pattern with a captured value can be longer than %d characters once filled (each value can take %d escaped): use contains or equals, or a shorter pattern" % (st["id"], PATTERN_MAX, 2 * CAPTURE_LEN))
    for i, st in enumerate(steps):
        said = set()
        for a in st.get("assertions") or []:
            for text in capture_texts(a):
                for name in PLACEHOLDER.findall(text):
                    if name in at and at[name] >= i and name not in said:
                        said.add(name)
                        errs.append("%s: reads {%s} before a step captures it: capture it in an earlier step" % (st["id"], name))

def plan_needs(plan):
    """(revision, what): the highest revision the plan's keys need, and the addition that needs it (None for revision 1)."""
    best = (1, None)
    for rev, what, uses in PLAN_NEEDS:
        if rev > best[0] and uses(plan):
            best = (rev, what)
    return best

def validate(plan, requirements=None):
    """Return a list of error strings; empty means valid. requirements is the set of requirement names a covers field may use; None when no specs folder is known."""
    import jsonschema
    major = plan.get("ct") if isinstance(plan, dict) else None
    if type(major) not in (int, float) or major not in (1, 2):
        return ["ct: unsupported plan major %r" % major]
    with open(SCHEMA_V2 if major == 2 else SCHEMA, encoding="utf-8") as f:
        schema = json.load(f)
    errs = []
    # The game's JSON reader refuses null; an empty YAML value (value:) is one. Offline blocks never reach the game.
    holes = null_paths({k: v for k, v in plan.items() if k != "offline"}) if isinstance(plan, dict) else []
    if holes:
        return ["%s: null is not allowed (the game cannot read it): give a value or leave the key out" % h for h in holes]
    if isinstance(plan, dict) and type(plan.get("needs")) in (int, float) and plan["needs"] % 1 == 0:
        if plan["needs"] > PLAN_REV:
            return ["needs: the plan needs plan revision %d; this ct.py reads up to %d: use newer tools" % (plan["needs"], PLAN_REV)]
        ceiling = PLAN_REV if major == 2 else 5
        if plan["needs"] > ceiling:
            return ["needs: the plan needs plan revision %d; ct:%d reads up to %d" % (plan["needs"], major, ceiling)]
        rev, what = plan_needs(plan)
        if plan["needs"] < rev:
            errs.append("needs: the plan uses %s, which needs plan revision %d, but it says needs %d: raise it or leave needs out (compile writes it)" % (what, rev, plan["needs"]))
    v = jsonschema.Draft202012Validator(schema)
    for e in sorted(v.iter_errors(plan), key=lambda e: list(map(str, e.path))):
        errs.append("%s: %s" % ("/".join(map(str, e.path)) or "<root>", e.message[:200]))
    if errs:
        return errs
    try:
        plan = expand_cases(plan)
    except ValueError as e:
        return [str(e)]
    if major == 2:
        for section in plan["sections"]:
            for step in section["steps"]:
                visual = step["visual"]
                visual_errors = list(v.evolve(schema={"$ref": "#/$defs/visual"}).iter_errors(visual))
                if visual_errors:
                    errs.append("%s: invalid visual: %s" % (step["id"], visual_errors[0].message))
                    continue
                checks = visual.get("checks", [])
                ids = [check["id"] for check in checks]
                if "input" in visual:
                    ids.append(visual["input"]["id"])
                if len(set(ids)) != len(ids):
                    errs.append("%s: duplicate visual check/input id" % step["id"])
                for check in checks:
                    if check["kind"] == "text":
                        try:
                            length = len(check["equals"].encode("utf-8"))
                        except UnicodeEncodeError:
                            length = 257
                        if length > 256:
                            errs.append("%s: visual text must be at most 256 UTF-8 bytes" % step["id"])
        if errs:
            return errs
    addon = plan["addon"]
    cats = {}
    for c in plan.get("categories", []):
        if str(c["id"]).lower() == "failed":
            errs.append("category id failed is reserved for /ct rerun failed")
        if c["id"] in cats:
            errs.append("duplicate category id %s" % c["id"])
        cats[c["id"]] = c
    for box, key, _ in display_fields(plan):
        if key == "cleanup":
            continue  # shown since #247; a plan that validated before keeps validating, cleanup_warnings says it
        if any(isinstance(s, str) and MARKDOWN.search(s) for s in lines_of(box[key])):
            where = "category %s %s" % (box.get("id"), key) if any(box is c for c in plan.get("categories") or []) else key   # as Plan.lua names it
            errs.append("markdown in %s: use native color codes (|cffffd100text|r), not backticks or **" % where)
            break
    for c in plan.get("commands") or []:
        why = command_problem(c, addon)
        if why:
            errs.append("commands: %s is not allowed (%s)" % (c, why))
    plan_cmds = plan_commands(plan)
    seen, macros = set(), {m["id"] for m in plan.get("macros", [])}
    for m in plan.get("macros", []):
        if not macro_allowed(m["text"], addon, plan_cmds):
            errs.append("macro %s: text not allowed" % m["id"])
    reqs = plan.get("requirements", {})
    for name, r in reqs.items():
        if "unmet" in r and not any(k in r for k in ("probe", "class", "profession")):
            errs.append("requirement %s: unmet needs a probe, class or profession" % name)
    logs = plan.get("logs", {})
    sec_ids = set()
    for sec in plan["sections"]:
        if str(sec["id"]).lower() == "failed" and not cats:
            errs.append("section id failed is reserved for /ct rerun failed (each section is a category)")
        if not ID.fullmatch(str(sec["id"])):
            errs.append("section id %r is not valid (lowercase letters, digits, . _ -)" % sec["id"])
        if sec["id"] in sec_ids:
            errs.append("duplicate section id %s" % sec["id"])
        sec_ids.add(sec["id"])
        check_covers(sec, 'section %s' % sec["id"], requirements, errs)
        for r in sec.get("requires", []):
            if r not in reqs:
                errs.append("section %s: unresolved requirement %s" % (sec["id"], r))
        if "category" in sec and sec["category"] not in cats:
            errs.append("section %s: unknown category %s" % (sec["id"], sec["category"]))
        for st in sec["steps"]:
            sid = st["id"]
            if not ID.fullmatch(str(sid)):
                errs.append("step id %r is not valid (lowercase letters, digits, . _ -)" % sid)
            if sid in seen:
                errs.append("duplicate step id %s" % sid)
            seen.add(sid)
            check_covers(st, sid, requirements, errs)
            if "category" in st and st["category"] not in cats:
                errs.append("%s: unknown category %s" % (sid, st["category"]))
            elif cats and "category" not in st and "category" not in sec:
                errs.append("%s: no category (the plan declares categories)" % sid)
            for r in st.get("requires", []):
                if r not in reqs:
                    errs.append("%s: unresolved requirement %s" % (sid, r))
            act = st["action"]
            if act["kind"] == "secure-macro" and act.get("macro") not in macros:
                errs.append("%s: macro %s not in plan macros" % (sid, act.get("macro")))
            if st.get("async"):
                if not st.get("auto"):
                    errs.append("%s: async needs auto" % sid)
                if "setup" in st or "setup" in sec or "call" in st or st.get("reload") == "after_action":   # a section's setup is merged into the step
                    errs.append("%s: async cannot have setup, a call or a reload: it is judged before the player does anything" % sid)
                for a in st.get("assertions", []):
                    if waits_for_background_end(a):
                        errs.append("%s: async cannot check that something did not happen (absence, missing, exactly or max): that needs a time window" % sid)
                        break
            if st.get("background"):
                if not st.get("auto"):
                    errs.append("%s: background needs auto" % sid)
                if st.get("async"):
                    errs.append("%s: background cannot be combined with async" % sid)
                if "setup" in st or "setup" in sec or "call" in st or st.get("reload") == "after_action":
                    errs.append("%s: background cannot have setup, a call or a reload" % sid)
                for a in st.get("assertions", []):
                    c = a.get("count") or {}
                    if not a.get("diagnostic") and (a.get("absent") or (a["kind"] == "fact" and a.get("op") == "missing") or "exactly" in c or "max" in c):
                        if a.get("scope") != "run":
                            errs.append("%s: background absence check needs scope: run" % sid)
                            break
            exp = st.get("expect")
            if plan.get("purpose") and isinstance(exp, list) and exp and all(isinstance(x, dict) and x.get("proof") == "check" for x in exp) and not st.get("auto"):
                errs.append("%s: every expect item is proved by a check (proof: check), so the step must set auto: true" % sid)
            if act["kind"] == "copy-slash" and not macro_allowed(act.get("text"), addon, plan_cmds):
                errs.append("%s: slash text not allowed%s" % (sid, "" if addon in SLASH else ": list its prefix in commands"))
            for c in act.get("commands", []):
                if not macro_allowed(c, addon, plan_cmds):
                    errs.append("%s: command not allowed: %s%s" % (sid, c, "" if addon in SLASH else " (list its prefix in commands)"))
            if st.get("auto") and "timeout" not in st and not st.get("background"):
                for a in st.get("assertions", []):
                    c = a.get("count") or {}
                    if not a.get("diagnostic") and (a.get("absent") or (a["kind"] == "fact" and a.get("op") == "missing")
                                                    or "exactly" in c or "max" in c):
                        errs.append("%s: auto step needs a timeout for a check that is judged at the end (absence, missing, exactly or max)" % sid)
                        break
            has_a = "assertions" in st["verify"]
            if has_a and not st.get("assertions"):
                errs.append("%s: verify assertions but none given" % sid)
            if st.get("assertions") and not has_a:
                errs.append("%s: assertions given but verify lacks assertions" % sid)
            if "reviewer" in st["verify"] and not st.get("reviewer"):
                errs.append("%s: verify reviewer but no reviewer text" % sid)
            for a in st.get("assertions", []):
                if a["kind"] in ("log", "log-sequence", "fact") and a["source"] not in logs:
                    errs.append("%s: unknown log source %s" % (sid, a["source"]))
                if a["kind"] in ("fact", "state"):
                    check_op(a, sid, errs)
                if a["kind"] == "state" and a.get("probe") == "item-count" and not is_num(a.get("id")):
                    errs.append("%s: item-count needs an id, a number" % sid)  # the schema holds id and bag to their types
                if a["kind"] in ("fact", "log"):
                    check_count(a, sid, errs)
                    c = a.get("count") or {}
                if a["kind"] == "log":
                    check_matcher(a, sid, "log assertion", errs)
                for i, m in enumerate(a.get("sequence", []) if a["kind"] == "log-sequence" else []):
                    check_matcher(m, sid, "sequence item", errs)
                    if isinstance(m, dict) and "within" in m and i == 0:
                        # The schema types within as a whole number, 1 to 600; a position in the sequence is not its job.
                        errs.append("%s: the first sequence item has no earlier line, so within does not apply" % sid)
                own = "[ct] step %s " % sid   # the game judges a result before it writes this line
                if a["kind"] == "log" and (own in a.get("contains", "") or a.get("equals", "").startswith(own)):
                    errs.append("%s: asserts its own result line (%s...); the game judges the result before it writes the line, so check it on a later step with scope run" % (sid, own))
    check_captures(plan, errs)
    block = plan.get("offline") or {}
    if block.get("predicts"):
        have = offline_step_ids(block)
        for sid, offs in block["predicts"].items():
            if sid not in seen:
                errs.append("offline.predicts: %s is not a step of the plan" % sid)
            errs += ["offline.predicts.%s: %s is not a step of the offline block" % (sid, o) for o in offs if o not in have]
    return errs

def offline_step_ids(block):
    """The ids ct offline gives each case of a block: offline.N for a step, offline.G.N for step N of group G."""
    if block.get("groups"):
        return {"offline.%d.%d" % (g, i) for g, grp in enumerate(block["groups"], 1) for i in range(1, len(grp["steps"]) + 1)}
    return {"offline.%d" % i for i in range(1, len(block.get("steps") or []) + 1)}


def warnings(plan):
    """(step id, command) for each allowed slash command that step text names but the step's commands lack."""
    known = set(SLASH.get(plan.get("addon"), [c for cmds in SLASH.values() for c in cmds])) | plan_commands(plan) | set(BUILTIN) | {"/console"}
    out = []
    for sec in plan["sections"]:
        for st in sec["steps"]:
            if st["action"].get("kind") == "copy-slash":
                continue  # its text is the command and already has a copy box
            text = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", joined(st["action"].get("text")))
            have = [h.lower() for h in st["action"].get("commands", [])]
            for m in re.finditer(r"(?<![\w/])(/[A-Za-z]+(?: [A-Za-z0-9]+)*)", text):
                cmd = m.group(1).lower()
                if cmd.split(" ")[0] in known and not any(cmd.startswith(h) or h.startswith(cmd) for h in have):
                    out.append((st["id"], m.group(1)))
    return out

def version_warning(plan):
    """A message when the first step of the plan does not check the version under test, else None."""
    st = plan["sections"][0]["steps"][0]
    text = " ".join([st.get("title", ""), joined(st.get("expect")), joined(st["action"].get("text"))] + [a.get("key", "") for a in st.get("assertions", [])])
    if "version" not in text.lower():
        return "%s: the first step does not check the version under test (a run on another build wastes the tester's time)" % st["id"]

STEP_NUMBER = re.compile(r"\b(?:check|step)\s+\d+(?:\.\d+)+\b", re.I)

def reference_warnings(plan):
    """Messages for player text (action text, setup, expect) that cites a step by number or by one of the plan's own dotted ids (#222).
    The card shows step titles, not ids. notes and reviewer are for the reviewer and are not read. A step whose notes say "on purpose" is
    left out, for text where the game shows the id (CheckThat's own chat lines)."""
    secs = expand_cases(plan)["sections"]
    ids = sorted({st["id"] for sec in secs for st in sec["steps"] if "." in st["id"]}, key=len, reverse=True)
    own = re.compile(r"(?<![\w.])(?:%s)(?![\w.]|\.\w)" % "|".join(map(re.escape, ids))) if ids else None
    out = []
    for sec in secs:
        for st in sec["steps"]:
            if "on purpose" in (st.get("notes") or "").lower():
                continue  # the game itself shows the id there, as CheckThat's own chat lines do
            for field, text in (("action text", joined((st.get("action") or {}).get("text"))), ("setup", st.get("setup")), ("expect", joined(st.get("expect")))):
                m = STEP_NUMBER.search(text or "") or (own and own.search(text or ""))
                if m:
                    out.append("%s: %s cites %r, but the card shows step titles, not numbers: say what the player did in that step" % (st["id"], field, m.group(0)))
    return out

def toc_version(path):
    """(text, number) from a TOC's ## Version: line, number = major*10000 + minor*100 + patch, or None when the file or line is
    missing or does not parse."""
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            m = re.search(r"^## Version:\s*(\d+)\.(\d+)(?:\.(\d+))?", f.read(), re.M)
    except OSError:
        return None
    if not m:
        return None
    major, minor, patch = int(m.group(1)), int(m.group(2)), int(m.group(3) or 0)
    return "%d.%d.%d" % (major, minor, patch), major * 10000 + minor * 100 + patch

def toc_version_raw(path):
    """The ## Version: text exactly as the TOC writes it (the addon reports this text as its version), or None."""
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            m = re.search(r"^## Version:\s*(\S+)", f.read(), re.M)
    except OSError:
        return None
    return m.group(1) if m else None

def plan_toc(plan, addon_src=None, addons=None):
    """The addon's TOC for version checks: the folder's *_Vanilla.toc (else its first TOC) with addon_src, else the plan's offline.toc
    (or its first offline.tocs entry) under the addons folder when that file exists. None when neither is known."""
    if addon_src:
        tocs = sorted(glob.glob(os.path.join(addon_src, "*.toc")))
        return next((t for t in tocs if t.endswith("_Vanilla.toc")), tocs[0] if tocs else None)
    block = plan.get("offline") or {}
    rel = block.get("toc") or next(iter((block.get("tocs") or {}).values()), None)
    path = rel and os.path.join(addons or default_addons(), rel)
    return path if path and os.path.isfile(path) else None

def version_text(n):
    return "%d.%d.%d" % (n // 10000, n // 100 % 100, n % 100)

def version_lag_warning(plan, toc, *, target=False):
    """A message when the first step's version fact (key version or entry.version, numeric) accepts an older build than the TOC says
    (#221), else None. For verification, only flag required comparisons that exclude the actual target."""
    have = toc and toc_version(toc)
    if not have:
        return None
    st = plan["sections"][0]["steps"][0]
    for a in st.get("assertions") or []:
        v = a.get("value")
        if a.get("kind") != "fact" or a.get("key") not in ("version", "entry.version") or isinstance(v, bool) or not isinstance(v, int):
            continue
        op = a.get("op")
        if target:
            if a.get("diagnostic") or a.get("addon") != plan["addon"]:
                continue
            if op in ("eq", "ne", "lt", "le", "gt", "ge") and not getattr(operator, op)(have[1], v):
                return "%s: version check %s %d excludes %s (%d)" % (st["id"], op, v, have[0], have[1])
            continue
        if (op in ("ge", "gt") and v < have[1]) or (op == "eq" and v != have[1]):
            return "%s: accepts %s; the addon is %s (%s): raise the version step's value to %d" % (st["id"], version_text(v), have[0], os.path.basename(toc), have[1])
    return None

PLAN_STEPS_MAX, SECTION_STEPS_MAX = 25, 10  # what one tester runs in one sitting (#162)

def size_warnings(plan):
    """Messages for a plan or section longer than a tester runs before a release. Steps are counted after cases expand,
    because the card shows each case as a step."""
    secs = expand_cases(plan)["sections"]
    out = ["section %s has %d steps (more than %d): split it, or move steps a unit test already proves out of the plan"
           % (sec.get("id"), len(sec["steps"]), SECTION_STEPS_MAX) for sec in secs if len(sec["steps"]) > SECTION_STEPS_MAX]
    n = sum(len(sec["steps"]) for sec in secs)
    if n > PLAN_STEPS_MAX:
        out.append("the plan has %d steps (more than %d): keep only what a fake game cannot prove, and split a larger scope "
                   "into a plan set (see \"Plan sets\" in docs/authoring-plans.md)" % (n, PLAN_STEPS_MAX))
    return out

FOUNDATION_STEPS_MAX = 12  # about one step per pillar (#219)
LOG_WORDS = re.compile(r"\blog(?:s|ged|ging)?\b(?!\s+(?:in|out|on)\b)", re.I)
PRESS_PROMPT = re.compile(r"\b(?:press|click)\s+(?:pass|fail|skip|partial)\b", re.I)
TRAILING_BOILERPLATE = re.compile(
    r"(?:\s+(?:The card (?:records the result|moves on) by itself\.|(?:Press|Click)\s+(?:Pass|Fail|Skip|Partial)[^.!?]*[.!?]))+$",
    re.I,
)
SENTENCE_SPLIT = re.compile(r"[.!?]+\s+(?=[A-Z0-9\"'(])")
SENTENCE_WORDS_MAX = 25
ABSENCE_TIMEOUT_MAX = 60

def _strip_color(text):
    return re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", text or "").strip()

def _sentences(text, strip_boilerplate=False):
    s = _strip_color(text)
    if strip_boilerplate:
        s = TRAILING_BOILERPLATE.sub("", s).strip()
    if not s:
        return []
    return [p.strip() for p in SENTENCE_SPLIT.split(s) if p.strip()]

def quality_warnings(plan):
    """Opt-in plan quality warnings when a plan declares purpose: multi-instruction Do/Expect strings,
    overly long player sentences, manual steps with required assertions that could be auto, manual steps
    missing a button-press prompt, and absence auto steps with timeout > 60s without notes."""
    if not plan.get("purpose"):
        return []
    out = []
    for sec in expand_cases(plan)["sections"]:
        for st in sec["steps"]:
            sid = st["id"]
            act = st.get("action") or {}
            notes = (st.get("notes") or "").strip()
            on_purpose = "on purpose" in notes.lower()
            is_copy_slash = act.get("kind") == "copy-slash"
            act_text = act.get("text")
            if not is_copy_slash and act_text is not None:
                if isinstance(act_text, str):
                    sents = _sentences(act_text)
                    if len(sents) > 1 and not on_purpose:
                        out.append("%s: action.text has %d sentences in one string: split into separate steps or a 2-6 item list" % (sid, len(sents)))
                    for s in sents:
                        wc = len(re.findall(r"\S+", s))
                        if wc > SENTENCE_WORDS_MAX:
                            out.append("%s: action.text sentence has %d words (more than %d): use short active sentences" % (sid, wc, SENTENCE_WORDS_MAX))
                elif isinstance(act_text, list):
                    for item in act_text:
                        sents = _sentences(item)
                        if len(sents) > 1 and not on_purpose:
                            out.append("%s: action.text item has %d sentences: put one instruction per item" % (sid, len(sents)))
                        for s in sents:
                            wc = len(re.findall(r"\S+", s))
                            if wc > SENTENCE_WORDS_MAX:
                                out.append("%s: action.text item has %d words (more than %d): use short active sentences" % (sid, wc, SENTENCE_WORDS_MAX))
            exp = st.get("expect")
            if exp is not None:
                if isinstance(exp, str):
                    sents = _sentences(exp, strip_boilerplate=True)
                    if len(sents) > 1 and not on_purpose:
                        out.append("%s: expect has %d sentences in one string: split into separate steps or a 2-6 item list" % (sid, len(sents)))
                    for s in sents:
                        wc = len(re.findall(r"\S+", s))
                        if wc > SENTENCE_WORDS_MAX:
                            out.append("%s: expect sentence has %d words (more than %d): use short active sentences" % (sid, wc, SENTENCE_WORDS_MAX))
                elif isinstance(exp, list):
                    for item in exp:
                        sents = _sentences(_item_text(item), strip_boilerplate=True)
                        if len(sents) > 1 and not on_purpose:
                            out.append("%s: expect item has %d sentences: put one result per item" % (sid, len(sents)))
                        for s in sents:
                            wc = len(re.findall(r"\S+", s))
                            if wc > SENTENCE_WORDS_MAX:
                                out.append("%s: expect item has %d words (more than %d): use short active sentences" % (sid, wc, SENTENCE_WORDS_MAX))
            assertions = st.get("assertions") or []
            if not st.get("auto"):
                req = [a for a in assertions if not a.get("diagnostic")]
                if req and not notes:
                    out.append("%s: manual step has required assertions and no notes: make it auto: true, or note why player judgment is needed" % sid)
                if isinstance(exp, list):
                    choices = {m.group(0).split()[-1].lower() for item in exp
                               if (m := PRESS_PROMPT.search(_strip_color(_item_text(item))))}
                    if len(choices) > 1:
                        out.append("%s: alternative verdicts appear as checkboxes: use one Expect string for the decision" % sid)
                last_exp = _strip_color(_item_text(exp[-1])) if isinstance(exp, list) and exp else (_strip_color(exp) if isinstance(exp, str) else "")
                if last_exp and not PRESS_PROMPT.search(last_exp):
                    out.append("%s: manual step expect does not end with a button press (for example \"Press Pass.\")" % sid)
            else:
                has_absence = any(not a.get("diagnostic") and (a.get("absent") or (a.get("kind") == "fact" and a.get("op") == "missing")) for a in assertions)
                timeout = st.get("timeout")
                if has_absence and isinstance(timeout, (int, float)) and timeout > ABSENCE_TIMEOUT_MAX and not notes:
                    out.append("%s: absence step has timeout %ds (more than %ds): shorten timeout or explain the wait in notes" % (sid, int(timeout), ABSENCE_TIMEOUT_MAX))
    return out

def wording_warnings(plan):
    """Messages for technical wording, only in a plan that declares a purpose (opt-in, #219): a slash command in action text
    (not a copy-slash step, whose text is the command) or in expect, and log words in expect. A foundation plan also warns
    above FOUNDATION_STEPS_MAX steps, counted after cases expand."""
    purpose = plan.get("purpose")
    if not purpose:
        return []
    known = set(SLASH.get(plan.get("addon"), [c for cmds in SLASH.values() for c in cmds])) | plan_commands(plan) | set(BUILTIN) | {"/console"}
    def commands(text):
        text = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", text or "")
        return [m.group(1) for m in re.finditer(r"(?<![\w/])(/[A-Za-z]+(?: [A-Za-z0-9]+)*)", text) if m.group(1).split(" ")[0].lower() in known]
    out = []
    secs = expand_cases(plan)["sections"]
    for sec in secs:
        for st in sec["steps"]:
            act = st.get("action") or {}
            if act.get("kind") != "copy-slash":
                for c in commands(joined(act.get("text"))):
                    out.append("%s: the action text shows %s: write what the player does, and keep the command behind Run" % (st["id"], c))
            for c in commands(joined(st.get("expect"))):
                out.append("%s: expect shows %s: say what the player sees on screen" % (st["id"], c))
            if LOG_WORDS.search(joined(st.get("expect"))):
                out.append("%s: expect speaks of the log: say what the player sees on screen, and leave the log to assertions" % st["id"])
    n = sum(len(sec["steps"]) for sec in secs)
    if purpose == "foundation" and n > FOUNDATION_STEPS_MAX:
        out.append("the foundation plan has %d steps (more than %d): keep about one step per pillar, and move the rest to a feature plan "
                   "(see \"Foundation and feature plans\" in docs/authoring-plans.md)" % (n, FOUNDATION_STEPS_MAX))
    return out

CARD_MOVES = re.compile(r"^/(ct|checkthat)\s+(pass|partial|fail|skip|undo|back|next|run|rerun|end|start|import)\b", re.I)

def card_move_warnings(plan):
    """[(step id, command)] for a manual step whose own commands (the Run button) or macro lines move the card or record a result,
    so the press records a result on the step or leaves it. A step whose notes say "on purpose" is left out."""
    out = []
    macros = {m.get("id"): m.get("text") or "" for m in plan.get("macros") or []}
    for sec in expand_cases(plan)["sections"]:
        for st in sec["steps"]:
            if st.get("auto") or "on purpose" in (st.get("notes") or "").lower():
                continue
            act = st.get("action") or {}
            lines = [l for c in act.get("commands") or [] for l in c.splitlines()]
            if act.get("kind") == "secure-macro":
                lines += macros.get(act.get("macro"), "").splitlines()
            for l in lines:
                if CARD_MOVES.match(l.strip()):
                    out.append((st["id"], l.strip()))
    return out

RUN_LINES, RUN_CHARS = 4, 255  # App.MAX_COPY in CheckThat/Model/App.lua, and the game's limit for a macro

def run_button_warnings(plan):
    """[(step id, why)] for a step whose commands together make no macro, so its card shows no working Run button. A step whose notes
    say "copy only", or whose text says that there is no Run button, is left out."""
    out = []
    macros = {m.get("id"): m.get("text") or "" for m in plan.get("macros") or []}
    for sec in expand_cases(plan)["sections"]:
        for st in sec["steps"]:
            act = st.get("action") or {}
            kind = act.get("kind")  # the same order as App.MacroText
            if kind == "secure-macro":
                text = macros.get(act.get("macro"), "")
            elif kind == "copy-slash":
                text = act.get("text") or ""
            else:
                text = "" if kind == "reload" else "\n".join(act.get("commands") or [])
            said = act.get("text") if isinstance(act.get("text"), str) else "\n".join(act.get("text") or [])
            if "copy only" in (st.get("notes") or "").lower() or "no run button" in said.lower():
                continue
            lines, size = sum(1 for l in text.split("\n") if l), len(text.encode("utf-8"))
            if lines > RUN_LINES:
                out.append((st["id"], "%d command lines, and a Run button holds %d" % (lines, RUN_LINES)))
            elif size > RUN_CHARS:
                out.append((st["id"], "%d characters of commands with their line breaks, and a Run button holds %d" % (size, RUN_CHARS)))
    return out

def cleanup_warnings(plan):
    """A step cleanup with Markdown: the card shows cleanup since #247, and the game does not render Markdown."""
    return ["%s: markdown in cleanup: use native color codes (|cffffd100text|r), not backticks or **" % st.get("id")
            for sec in plan.get("sections", []) for st in sec.get("steps", [])
            if isinstance(st.get("cleanup"), str) and MARKDOWN.search(st["cleanup"])]

def print_warnings(plan, toc=None):
    n = 0
    w = version_lag_warning(plan, toc)
    if w:
        print("warning: " + w); n += 1
    for sid, cmd in card_move_warnings(plan):
        print("warning: %s: the Run button sends %s, which moves the card or records a result. Say so in notes (on purpose) or take it out of commands" % (sid, cmd)); n += 1
    for sid, why in run_button_warnings(plan):
        print("warning: %s: no Run button: %s. Split the step, or write copy only in notes when the player copies the commands" % (sid, why)); n += 1
    for sid, cmd in warnings(plan):
        print("warning: %s: command named in text but not in commands: %s" % (sid, cmd)); n += 1
    w = version_warning(plan)
    if w:
        print("warning: " + w); n += 1
    for w in size_warnings(plan) + wording_warnings(plan) + quality_warnings(plan) + reference_warnings(plan) + cleanup_warnings(plan):
        print("warning: " + w); n += 1
    return n

def merge_sections(plan):
    """Compile section requirements, setup and clients into each step."""
    out = expand_cases(plan)
    # All digest consumers must see the same revision as the imported string.
    rev, _ = plan_needs(plan)
    if rev > 1 or "needs" in plan:
        out["needs"] = max(rev, plan.get("needs", 1))
    # Line checks can pass a section fragment without a format header.
    out["kind"], out["ct"] = "plan", int(out.get("ct", 1))
    out.pop("offline", None)  # tools only: the game never receives it
    out.pop("purpose", None)  # tools only, like offline
    for sec in out["sections"]:
        sec.pop("covers", None)  # tools only, like offline
        for st in sec["steps"]:
            st.pop("covers", None)
            if isinstance(st.get("expect"), list):
                st["expect"] = [x["text"] if isinstance(x, dict) else x for x in st["expect"]]
        sreq, ssetup, scl = sec.pop("requires", []), sec.pop("setup", None), sec.get("clients")
        scat = sec.pop("category", None)
        sshare = sec.pop("share", None)
        if sshare and sshare != "none" and "share" not in sec["steps"][-1]:
            sec["steps"][-1]["share"] = sshare
        for st in sec["steps"]:
            st["requires"] = list(dict.fromkeys(sreq + st.get("requires", [])))
            if not st["requires"]:
                del st["requires"]
            if scat and "category" not in st:
                st["category"] = scat
            if ssetup:
                st["setup"] = (ssetup + " " + st["setup"]).strip() if st.get("setup") else ssetup
            if scl and "clients" not in st:
                st["clients"] = scl
            if st.get("clients"):   # the short names (#252) compile to the long ones, which every CheckThat reads
                st["clients"] = list(dict.fromkeys(CLIENT_ALIAS.get(c, c) for c in st["clients"]))
        sec.pop("clients", None)
    return out


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def encode(obj):
    js = canonical(obj).encode("ascii")
    c = zlib.compressobj(9, zlib.DEFLATED, -15)
    packed = c.compress(js) + c.flush()
    return "%s%08x!%s" % (PREFIX, zlib.adler32(js) & 0xFFFFFFFF, base64.b64encode(packed).decode("ascii"))


MAX_INFLATED = 2000000  # CheckThat/Model/Codec.lua LIMITS.inflated
MAX_ENCODED = 120000   # CheckThat/Model/Codec.lua LIMITS.encoded: the longest string the game imports


def safe_name(s):
    """One safe filename component: no separators, no dots at the start, never empty."""
    s = re.sub(r"[^A-Za-z0-9._-]", "_", str(s)).lstrip(".")
    return s or "_"


def export_form(run):
    """The run as /ct export sends it: open attempts carry snapshots in the saved variables, not in an export."""
    run = copy.deepcopy(run)
    for rec in (run.get("steps") or {}).values():
        for a in rec.get("attempts") or []:
            a.pop("snapshots", None)
            a.pop("openCoverage", None)
            a.pop("reloaded", None)   # set when the game reloads with the attempt open; it does not change the revision
    run.pop("current", None)   # the step the card shows: browsing moves it without a new revision
    run.pop("snapshots", None)   # the run's start positions (scope run): saved variables only, like an attempt's
    return run

def note_problem(dest, text):
    """Keep what collect could not store, so a later status still shows it."""
    p = os.path.join(dest, "problems.log")
    if os.path.exists(p):
        with open(p, encoding="utf-8") as fh:
            if text in fh.read().splitlines():
                return
    with open(p, "a", encoding="utf-8") as fh:
        fh.write(text + "\n")

def revision_aliases(folder, files):
    """Inspect only duplicate revision numbers, including copies made outside collect."""
    copies = collections.defaultdict(list)
    for path in files:
        number = int(os.path.basename(path)[1:-5])
        copies[number].append(path)
    for number, paths in copies.items():
        if len(paths) < 2:
            continue
        try:
            if len({canonical(export_form(read_revision(path))) for path in paths}) == 1:
                continue
        except (ValueError, OSError):
            # A readable pass cannot resolve a damaged copy of the same revision.
            pass
        yield (os.path.basename(folder), str(number)), ", ".join(map(os.path.basename, paths))


def revision_conflicts(dest):
    """Count distinct run/revision collisions in stored copies, collection logs and rejected imports."""
    conflicts = {key for folder in glob.glob(os.path.join(dest, "runs", "*"))
                 for key, _ in revision_aliases(folder, rev_files(folder))}
    try:
        with open(os.path.join(dest, "problems.log"), encoding="utf-8") as fh:
            pattern = re.compile(r"run (.+) revision (\S+) already stored with different content")
            conflicts.update((safe_name(match[1]), match[2]) for line in fh if (match := pattern.match(line)))
    except FileNotFoundError:
        pass
    return len(conflicts)


def write_revision(dest, run):
    """Store one run revision. Refuse a path outside dest and a different run that reuses an id and revision.
    Returns "new", "same" or "conflict"."""
    check_major(run)
    base = os.path.realpath(os.path.join(dest, "runs"))
    rp = os.path.realpath(os.path.join(base, safe_name(run["runId"])))
    if os.path.dirname(rp) != base:
        raise ValueError("run id leaves the runs folder")
    os.makedirs(rp, exist_ok=True)
    rev = int(run.get("revision", 0))
    if rev < 0:
        raise ValueError("revision is negative")
    rj = os.path.join(rp, "r%d.json" % rev)
    text = json.dumps(run, indent=1, sort_keys=True)
    if os.path.exists(rj):
        try:
            with open(rj, encoding="utf-8") as fh:
                stored = json.load(fh)
        except (ValueError, OSError):
            # An interrupted write left a partial file. Keep it aside and store this revision again.
            os.replace(rj, rj + ".damaged")
            return write_revision(dest, run)
        try:
            check_major(stored)
        except MajorError as e:
            raise MajorError("the stored %s is kept as it is: %s" % (os.path.basename(rj), e))
        try:
            same = canonical(export_form(stored)) == canonical(export_form(run))
        except (AttributeError, TypeError, ValueError):
            same = False
        return "same" if same else "conflict"
    # Write the whole file under another name, then publish it without overwriting: a stop in between leaves no partial
    # revision, and two collectors cannot both write the same one.
    tmp = "%s.%d.tmp" % (rj, os.getpid())
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(text)
    try:
        os.link(tmp, rj)
    except FileExistsError:
        os.remove(tmp)
        return write_revision(dest, run)
    except OSError:
        os.replace(tmp, rj)   # a file system with no hard links
        return "new"
    os.remove(tmp)
    return "new"


def decode(s):
    s = s.strip()
    m = re.match(r"^!CT(\d+)!([0-9a-fA-F]{8})!(.+)$", s, re.S)
    if not m:
        raise ValueError("not a CT string")
    if m.group(1) != "1":
        raise ValueError("unsupported version " + m.group(1))
    # Stop inflating at the same cap the addon uses: a tiny string must not expand without limit.
    d = zlib.decompressobj(-15)
    raw = d.decompress(base64.b64decode("".join(m.group(3).split()), validate=True), MAX_INFLATED + 1)
    if len(raw) > MAX_INFLATED or d.unconsumed_tail:
        raise ValueError("decoded data too large")
    if "%08x" % (zlib.adler32(raw) & 0xFFFFFFFF) != m.group(2).lower():
        raise ValueError("checksum mismatch")
    def unique_keys(pairs):
        obj = {}
        for key, value in pairs:
            if key in obj:
                raise ValueError("duplicate key %r" % key)
            obj[key] = value
        return obj

    obj = json.loads(raw.decode("utf-8"), object_pairs_hook=unique_keys)
    if isinstance(obj, dict) and obj.get("kind") == "plan":
        major = obj.get("ct")
        if type(major) not in (int, float) or major not in (1, 2):
            raise ValueError("unsupported plan major %r" % major)
        if major == 1:
            # Legacy wire plans can carry fields that the source schema does not declare.
            needs = obj.get("needs")
            if type(needs) in (int, float) and needs > 5:
                raise ValueError("ct:1 reads up to plan revision 5")
            sections = obj.get("sections")
            if isinstance(sections, list):
                for section in sections:
                    steps = section.get("steps") if isinstance(section, dict) else None
                    if isinstance(steps, list) and any(isinstance(step, dict) and "visual" in step for step in steps):
                        raise ValueError("visual requirements need ct:2")
        else:
            if obj.get("needs") != 6:
                raise ValueError("ct:2 requires wire needs 6")
            errors = validate(obj)
            if errors:
                raise ValueError(errors[0])
    return obj


# ---------------------------------------------------------------- markdown conversion

ITEM = re.compile(r"^(?:- \[[ xX]\]\s+|\d+\.\s+)(.*)$")


# Display text is shown by the game, which does not render Markdown. Use native color codes instead:
# **bold** becomes gold, `code` becomes light blue; titles, section names and reviewer text lose the marks.
DISPLAY_RICH = ("setup", "cleanup", "expect", "intro", "preamble", "handoff", "notes")
MARKDOWN = re.compile(r"`|\*\*")


def plain(s):
    return re.sub(r"\*\*|`", "", s)


def _item_text(x):
    return x["text"] if isinstance(x, dict) else x


def lines_of(v):
    """Action text and expect are one sentence or a list of them: the list, with a sentence as a list of one."""
    return [_item_text(x) for x in v] if isinstance(v, list) else [] if v is None else [v]

def joined(v):
    """One string for action text or expect, a list joined with spaces."""
    return " ".join(_item_text(x) for x in v) if isinstance(v, list) else (v or "")

def native(s):
    s = s.replace("|", "||")
    s = re.sub(r"\*\*(.+?)\*\*", lambda m: "|cffffd100" + m.group(1) + "|r", s)
    s = re.sub(r"`([^`]+)`", lambda m: "|cff99ccff" + m.group(1) + "|r", s)
    return s


def display_fields(plan):
    """Yield (container, key, kind) for every player-visible text field."""
    if "title" in plan:
        yield plan, "title", "plain"
    for req in (plan.get("requirements") or {}).values():
        if isinstance(req, dict) and "text" in req:
            yield req, "text", "rich"
    for k in ("preamble", "handoff"):
        if k in plan:
            yield plan, k, "rich"
    for cat in plan.get("categories") or []:
        if isinstance(cat, dict):
            if "title" in cat:
                yield cat, "title", "plain"
            if "intro" in cat:
                yield cat, "intro", "rich"
    for sec in plan.get("sections", []):
        yield sec, "title", "plain"
        if "intro" in sec:
            yield sec, "intro", "rich"
        if "setup" in sec:
            yield sec, "setup", "rich"
        for st in sec.get("steps", []):
            yield st, "title", "plain"
            for k in ("setup", "cleanup", "expect", "notes"):
                if k in st:
                    yield st, k, "rich"
            if "reviewer" in st:
                yield st, "reviewer", "plain"
            if "text" in st.get("action", {}):
                yield st["action"], "text", "rich"
            for a in st.get("assertions", []):
                if "label" in a:
                    yield a, "label", "rich"


def nativize(plan):
    """Convert Markdown marks in every display field to native formatting, in place."""
    for box, key, kind in display_fields(plan):
        v = box[key]
        conv = (lambda s: plain(s) if kind == "plain" else native(s))
        if isinstance(v, list):
            box[key] = [conv(s) if isinstance(s, str) and MARKDOWN.search(s) else s for s in v]
        elif isinstance(v, str) and MARKDOWN.search(v):
            box[key] = conv(v)
    return plan


def slug(s):
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")[:40] or "x"


def split_item(lines):
    """lines of one item -> (action, check, log). Continuations are indented."""
    head, rest = lines[0], lines[1:]
    action, check, log, cur = [head], [], [], None
    for l in rest:
        t = l.strip()
        if t.startswith("Check:"):
            cur = check; cur.append(t[6:].strip())
        elif t.startswith("Log:"):
            cur = log; cur.append(t[4:].strip())
        elif t:
            (cur if cur is not None else action).append(t)
    return " ".join(action), " ".join(check), " ".join(log)


def literals(log):
    """Backticked or quoted literals without placeholders: safe contains-matchers."""
    out = []
    for m in re.finditer(r"`([^`]+)`", log):
        t = m.group(1)
        if not re.search(r"[<>]|\.\.\.|\bN\b", t) and len(t) > 3:
            out.append(t)
    return out


def from_md(path, addon):
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    parts = re.split(r"^## ", text, flags=re.M)
    pre = parts[0]
    prefix = {"KeepThat": "kt", "DontDoThat": "ddt", "ClosestVendor": "cv"}.get(addon) or (re.sub(r"[^a-z0-9]", "", addon.lower())[:12] or "step")
    plan = {"ct": 1, "kind": "plan", "addon": addon,
            "title": "%s in-game test plan" % addon,
            "preamble": re.sub(r"^# .*\n", "", pre).strip(),
            "logs": copy.deepcopy(LOGS.get(addon, {})),
            "requirements": {"addon-loaded": {"text": "%s is loaded" % addon, "probe": "addon-loaded", "name": addon}},
            "sections": []}
    allow = SLASH.get(addon, [])
    for part in parts[1:]:
        head, _, body = part.partition("\n")
        m = re.match(r"^(\d+)\.?\s*(.*)$", head.strip())
        num, title = (m.group(1), m.group(2)) if m else (str(len(plan["sections"])), head.strip())
        blocks, cur, intro = [], None, []
        for line in body.split("\n"):
            if ITEM.match(line):
                cur = [ITEM.match(line).group(1)]; blocks.append(cur)
            elif cur is not None and (line.startswith(" ") or line.startswith("\t")):
                cur.append(line)
            elif cur is None and line.strip():
                intro.append(line.strip())
            elif cur is not None and line.strip() == "":
                cur = None if blocks else cur
        steps = []
        for k, blk in enumerate(blocks, 1):
            action, check, log = split_item(blk)
            bold = re.match(r"^\*\*(.+?)\*\*\s*(.*)$", action)
            stitle = bold.group(1).rstrip(".") if bold else " ".join(action.split()[:8]).rstrip(".,:;")
            atext = bold.group(2) if bold and bold.group(2) else action
            cmds = [c for c in dict.fromkeys(re.findall(r"`(/[^`]+)`", atext)) if macro_allowed(c, addon)]
            act = {"kind": "manual", "text": atext}
            if cmds:
                act["commands"] = cmds
            step = {"id": "%s.s%s.%d" % (prefix, num, k), "title": stitle, "action": act,
                    "expect": check or "See the action text.", "verify": ["player"]}
            lead = atext.lstrip("*").lower()
            if lead.startswith(("optional: install tomtom, and waypointui (wow forever only)", "wow forever only")):
                step["clients"] = ["forever-camelot"]
            elif lead.startswith("classic era only"):
                step["clients"] = ["classic-era"]
            if "reload" in atext.lower() and re.search(r"\/reload", atext):
                step["reload"] = "after_action"
            if log and not log.lower().startswith("none"):
                step["verify"] = ["player", "reviewer"]
                step["reviewer"] = log
                lits = literals(log)
                if lits:
                    step["verify"].append("assertions")
                    step["assertions"] = [{"kind": "log", "source": "debug", "contains": s, "diagnostic": True} for s in lits[:4]]
            steps.append(step)
        if steps:
            sec = {"id": "s" + num, "title": title, "steps": steps}
            hint = (title + " " + " ".join(intro)).lower()
            if re.search(r"forever only", hint):
                sec["clients"] = ["forever-camelot"]
            elif re.search(r"classic era only", hint):
                sec["clients"] = ["classic-era"]
            if intro:
                sec["intro"] = " ".join(intro)
            plan["sections"].append(sec)
    return nativize(plan)


# ---------------------------------------------------------------- offline replay

SV_COPY = re.compile(r"^(.*)\.[0-9a-f]{10}\.lua$")
SAME_COLLECT = 60  # seconds of slack: one collect writes its copies within this of each other

def sv_copy_parts(name):
    """(prefix up to and including Account__<name>, the folders after it, the file name) of a collected copy such as
    _forever___WTF__Account__A__91__Testchar3-Realm__SavedVariables__ClosestVendor.<hash>.lua, or None when the name has no account."""
    m = SV_COPY.match(name)
    parts = m.group(1).split("__") if m else []
    if "Account" not in parts:
        return None
    i = parts.index("Account")
    rest = parts[i + 2:]
    if len(rest) < 2 or rest[-2] != "SavedVariables":
        return None
    return "__".join(parts[:i + 2]), rest[:-2], rest[-1]

def character_folder_matches(folders, character):
    """True when a character folder (the folders between the account and SavedVariables) belongs to the run's character, Name-Realm.
    Forever names the folder Name-Realm, Era Realm/Name with spaces in the realm. A realm of ? matches on the name alone."""
    if not folders or not character:
        return False
    name, _, realm = str(character).partition("-")
    last = folders[-1]
    if last == character:
        return True
    if realm == "?":
        return last == name or last.partition("-")[0] == name
    return last == name and len(folders) >= 2 and folders[-2].replace(" ", "") == realm

def run_sv_files(dest, run_id):
    """(files, notes) to replay a plan against a collected run (#223): the newest collected CheckThat.lua that holds the run at its
    newest stored revision, and the copies of the same client and account, account-wide and from the run's own character folder,
    each the newest copy collected no later than that CheckThat copy. Raises ValueError for an unknown run or one no copy holds."""
    revs = rev_files(os.path.join(dest, "runs", safe_name(run_id)))
    run = None
    for p in reversed(revs):
        try:
            run = read_run(p); break
        except (ValueError, OSError):
            continue
    if run is None:
        raise ValueError("no stored run %s under %s: collect first (ct.py collect)" % (run_id, os.path.join(dest, "runs")))
    rev = run.get("revision")
    copies = []
    for p in glob.glob(os.path.join(dest, "sv", "*.lua")):
        parts = sv_copy_parts(os.path.basename(p))
        if parts:
            copies.append((os.path.getmtime(p), p, parts))
    chosen = None
    for mt, p, (prefix, folders, fname) in sorted(copies, reverse=True):
        if fname != "CheckThat" or folders:
            continue
        with open(p, encoding="utf-8", errors="replace") as fh:
            if '"%s"' % run_id not in fh.read():   # cheap: decode only a copy that names the run
                continue
        try:
            db = sv_json(p).get("CheckThatDB") or {}
        except Exception:
            continue
        g = db.get("global") if isinstance(db, dict) else None
        runs = (g.get("runs") if isinstance(g, dict) else None) or (db.get("runs") if isinstance(db, dict) else None) or {}
        held = runs.get(run_id) if isinstance(runs, dict) else None
        if isinstance(held, dict) and held.get("revision") == rev:
            chosen = (mt, p, prefix); break
    if not chosen:
        raise ValueError("no collected CheckThat.lua holds run %s at revision %s: collect again after /reload (ct.py collect)" % (run_id, rev))
    mt0, ct_path, prefix = chosen
    # collect stores each content once, so a file that did not change keeps the copy of its first collect: the content in effect at
    # the CheckThat copy's collect is the newest copy no later than it (with SAME_COLLECT slack for one collect's own seconds)
    by_file = {}
    for mt, p, (pre, folders, fname) in copies:
        if pre != prefix or fname == "CheckThat" or (folders and not character_folder_matches(folders, run.get("character"))):
            continue
        by_file.setdefault((tuple(folders), fname), []).append((mt, p))
    files, notes = [ct_path], []
    for key in sorted(by_file):
        found = sorted(by_file[key])
        before = [c for c in found if c[0] <= mt0 + SAME_COLLECT]
        mt, p = before[-1] if before else found[0]
        files.append(p)
        if not before:
            notes.append("%s was first collected %s after the CheckThat copy: it may hold lines written after the run" % (os.path.basename(p), age(mt - mt0)))
    return files, notes

def replay_fact(plan, selector):
    sid, key = selector
    matches = [(step, i, check) for section in plan["sections"] for step in section["steps"] if step["id"] == sid
               for i, check in enumerate(step.get("assertions", []))
               if check["kind"] == "fact" and check["key"] == key and not check.get("diagnostic")]
    if len(matches) != 1:
        raise ValueError("select one required fact by step ID and key")
    step, index, check = matches[0]
    source = plan.get("logs", {}).get(check["source"], {})
    if (source.get("global") != "CheckThatDB" or source.get("path") != "global.facts"
            or source.get("format") != "strings" or check.get("which", "last") != "last"
            or check.get("count") or check["op"] not in ("eq", "ne", "lt", "le", "gt", "ge", "between", "approx")
            or any(PLACEHOLDER.search(text) for text in capture_texts(check))):
        raise ValueError("select a last-value comparison on CheckThatDB.global.facts without captures")
    return step, index, check


def step_categories(plan):
    return {st["id"]: st.get("category", sec.get("category", sec.get("id")))
            for sec in plan["sections"] for st in sec["steps"]}


def saved_order_conflicts(run, positions):
    if "order" not in run:
        return set()
    order = run["order"]
    known = [positions[sid] for sid in order if sid in positions]
    if known != sorted(known):
        return set(positions)
    counts = collections.Counter(order)
    return {sid for sid in positions if counts[sid] != 1}


def selection_conflict(run, sid, category, order_conflicts):
    return (sid in order_conflicts
            or (category and run.get("cat", {}).get(sid, category) != category)
            or (category and "selected" in run and run["selected"].get(category) is not True))


def attempt_on_build(attempt, run, build):
    return attempt.get("build", run.get("build")) == build and attempt.get("finishedBuild", build) == build


def settled_attempts(run, attempts):
    """Compare only recorded times within this card. Background cards can finish in any order."""
    previous = run.get("started")
    if "started" in run and not is_num(previous):
        return False
    for i, attempt in enumerate(attempts, 1):
        if attempt.get("verdict") not in ("pass", "partial", "fail", "skip", "unverified"):
            return False
        if "n" in attempt and (not _pos(attempt["n"]) or attempt["n"] != i):
            return False
        for key in ("started", "finished"):
            if key in attempt:
                stamp = attempt[key]
                if not is_num(stamp) or (previous is not None and stamp < previous):
                    return False
                previous = stamp
    return not _pos(run.get("endedAt")) or previous is None or previous <= run["endedAt"]


def failed_fact(plan, dest, rid, version, selector):
    """Read the final attempt, never a later entry in the session log."""
    step, index, check = replay_fact(plan, selector)
    skipped = []
    run = latest_runs(dest, skipped, verify_identity=True).get(safe_name(rid))
    if skipped or revision_conflicts(dest):
        raise ValueError("resolve unreadable or conflicting evidence first")
    if not run or run.get("runId") != rid or not finished(run, plan):
        raise ValueError("select a finished run by exact ID")
    client = FLAVOR.get(run.get("client"))
    if (not client or (step.get("clients") and run["client"] not in step["clients"])
            or run.get("targetVersion") != version or run.get("planDigest") != encode(plan).split("!")[2]
            or run.get("addon") != plan["addon"] or run.get("planTitle") != plan["title"]):
        raise ValueError("run does not match client, plan or expected version")
    with open(os.path.join(ROOT, "tools", "clients", client + ".json"), encoding="utf-8") as f:
        build = json.load(f)["build"]
    categories = step_categories(plan)
    positions = {sid: i for i, sid in enumerate(categories)}
    if selection_conflict(run, step["id"], categories[step["id"]], saved_order_conflicts(run, positions)):
        raise ValueError("step conflicts with the saved selection or order")
    record = run["steps"].get(step["id"], {})
    attempts = record.get("attempts") or []
    if not attempts or not settled_attempts(run, attempts):
        raise ValueError("need a complete ordered attempt history")
    attempt = attempts[-1]
    outcomes = attempt.get("outcomes", [])
    if (not attempt_on_build(attempt, run, build) or record.get("verdict") != "fail"
            or attempt.get("verdict") != "fail" or len(outcomes) != len(step["assertions"])):
        raise ValueError("need a failed final attempt on the simulator build")
    outcome = outcomes[index]
    hits = outcome.get("hits", [])
    if (outcome.get("result") != "fail" or outcome.get("diagnostic") or outcome.get("kind") != "fact"
            or outcome.get("source") != check["source"] or not outcome_matches_assertion(outcome, check)
            or len(hits) != 1):
        raise ValueError("the selected fact has no single recorded failure")
    return numeric_fact(check, hits[0].get("line"), hits[0].get("value") or "")


def numeric_fact(check, line, expected=None):
    prefix = f'[{check["addon"]}] {check["key"]}='
    value = line[len(prefix):] if isinstance(line, str) and line.startswith(prefix) else ""
    if (not re.fullmatch(r"-?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?", value)
            or not math.isfinite(float(value)) or expected is not None and value != expected):
        raise ValueError("need an intact numeric fact matching the selected addon and key")
    return prefix + value


def fact_fixture(line):
    return 'CheckThatDB = { global = { facts = { ' + json.dumps(line, ensure_ascii=False) + ' } } }\n'


def replay_failed_fact(plan, args):
    errors = validate(plan)
    if errors:
        raise ValueError("; ".join(errors))
    compiled = merge_sections(plan)
    line = failed_fact(compiled, args.dest, args.run, args.expect_version, args.fact)
    with tempfile.TemporaryDirectory() as folder:
        # Only a validated numeric value crosses from the run into the fixture.
        write_out(os.path.join(folder, "CheckThat.lua"), fact_fixture(line))
        write_out(os.path.join(folder, "fixture.json"), json.dumps({"digest": encode(compiled).split("!")[2]}) + "\n")
        items, notes = replay_plan(plan, folder, fact=args.fact)
        if len(items) != 1 or items[0]["result"] != "fail":
            raise ValueError("the recorded fact did not reproduce the failure")
        if args.save_fixture:
            shutil.copytree(folder, args.save_fixture)
        return items, notes


def replay_plan(plan, fixture, today=None, *, fact=None):
    """Judge each required log and fact check of a plan against the SavedVariables files in a fixture folder.
    Returns (items, notes): items are {step, label, result: pass|fail|skipped, why}; notes are warnings about the fixture.
    Needs luajit. The fixture folder holds the *.lua files and may hold fixture.json: {"recorded": "YYYY-MM-DD", "digest": "<plan digest>"}.
    fixture may also be a list of *.lua files (run_sv_files), which has no fixture.json."""
    import datetime, tempfile
    errs = validate(plan)
    if errs:
        raise ValueError("the plan is not valid: " + "; ".join(errs))
    merged = merge_sections(plan)
    digest = encode(merged)[len(PREFIX):len(PREFIX) + 8]
    if fact:
        selected, _, check = replay_fact(merged, fact)
        merged["sections"] = [{"steps": [dict(selected, assertions=[check])]}]
    notes, meta = [], {}
    if isinstance(fixture, list):   # the copies run_sv_files picked for a collected run
        files = fixture
    else:
        files = sorted(glob.glob(os.path.join(fixture, "*.lua")))
        if not files:
            raise ValueError("no SavedVariables *.lua file in " + fixture)
        try:
            with open(os.path.join(fixture, "fixture.json"), encoding="utf-8") as f:
                meta = json.load(f)
        except (OSError, ValueError):
            notes.append("fixture.json is missing or unreadable: the fixture's age and plan digest are unknown")
    if meta.get("recorded"):
        days = ((today or datetime.date.today()) - datetime.date.fromisoformat(meta["recorded"])).days
        notes.append("fixture recorded %s (%d days ago)" % (meta["recorded"], days))
    if meta.get("digest") and meta["digest"] != digest:
        notes.append("stale fixture: it was recorded with plan digest %s, this plan is %s" % (meta["digest"], digest))
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "plan.json")
        with open(path, "w", encoding="utf-8") as f:
            f.write(canonical(merged))
        if fact:
            # Parse the isolated observation as data. Never execute the supplied file.
            if len(files) != 1:
                raise ValueError("--fact expects a single numeric fact fixture")
            try:
                facts = sv_json(files[0])["CheckThatDB"]["global"]["facts"]
            except (KeyError, TypeError):
                facts = None
            if not isinstance(facts, list) or len(facts) != 1:
                raise ValueError("--fact expects one CheckThat fact")
            files = [os.path.join(d, "CheckThat.lua")]
            write_out(files[0], fact_fixture(numeric_fact(check, facts[0])))
        r = run_luajit([os.path.join(ROOT, "tools", "replay_sv.lua"), path] + files)
    if r.returncode:
        raise RuntimeError(r.stderr.strip())
    return json.loads(r.stdout), notes


def replay_junit(plan, items, properties=None, system_out=None):
    """properties is a dict for suite-level <properties>; system_out is suite-level text (offline: the nil-read report)."""
    from xml.etree import ElementTree as ET
    count = lambda k: str(sum(i["result"] == k for i in items))
    suite = ET.Element("testsuite", name=plan["title"], tests=str(len(items)), failures=count("fail"), skipped=count("skipped"))
    if properties:
        props = ET.SubElement(suite, "properties")
        for k, v in properties.items():
            ET.SubElement(props, "property", name=k, value=str(v))
    for i in items:
        case = ET.SubElement(suite, "testcase", classname=i["step"], name=i["label"])
        if i["result"] == "fail":
            ET.SubElement(case, "failure", message=i["why"] or "")
        elif i["result"] == "skipped":
            ET.SubElement(case, "skipped", message=i["why"] or "")
    if system_out:
        ET.SubElement(suite, "system-out").text = system_out
    return '<?xml version="1.0" encoding="UTF-8"?>\n' + ET.tostring(suite, encoding="unicode") + "\n"


# ---------------------------------------------------------------- flow replay and line source check

def default_addons():
    """The folder above the repository: this checkout's, or (installed skill, no .git beside ct.py) the current folder's."""
    return os.path.dirname(ROOT) if os.path.exists(os.path.join(ROOT, ".git")) else os.path.dirname(os.getcwd())


def write_out(path, text):
    """Write text to a file the user named with -o or --out, creating the folders above it."""
    folder = os.path.dirname(os.path.abspath(path))
    os.makedirs(folder, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)

def run_progress(cmd, cwd, timeout, env, progress):
    """subprocess.run for a test file. The limit starts again each time the program adds a line to the progress file. A line that starts
    with "+" names work in a copy of the process, which ends itself at the limit and reports it, so this side waits a little longer."""
    with subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, cwd=cwd, env=env) as p:
        seen, since, allowed = 0, time.monotonic(), timeout
        try:
            while True:
                try:
                    out, err = p.communicate(timeout=max(0.01, min(1, since + allowed - time.monotonic())))
                    return subprocess.CompletedProcess(cmd, p.returncode, out, err)
                except subprocess.TimeoutExpired as e:
                    with contextlib.suppress(OSError), open(progress, "rb") as f:
                        if os.fstat(f.fileno()).st_size > seen:
                            text = f.read()
                            seen, since = len(text), time.monotonic()
                            allowed = timeout + (COPY_GRACE if text.splitlines()[-1].startswith(b"+") else 0)
                    if time.monotonic() >= since + allowed:
                        raise subprocess.TimeoutExpired(cmd, timeout, e.stdout, e.stderr) from None
        except BaseException:
            p.kill()
            if os.name != "nt":   # a copy of the process can still hold the other end, so nothing waits for its end
                p.stdout.close(); p.stderr.close()
            raise

COPY_GRACE = 40   # seconds

def run_luajit(cmd, cwd=None, timeout=None, *, env=None, progress=None):
    try:
        with slots.slot(os.path.basename(cmd[0]) if cmd else "") as held:  # the timeout starts after the wait
            if held:
                env = dict(os.environ if env is None else env, **held)
            start = time.monotonic()
            if progress:
                r = run_progress(["luajit"] + cmd, cwd, timeout, env, progress)
            else:
                r = subprocess.run(["luajit"] + cmd, capture_output=True, text=True, cwd=cwd, timeout=timeout, env=env)
            r.seconds = time.monotonic() - start
            return r
    except FileNotFoundError:
        raise ValueError("this command needs luajit, which is not installed. Install it with: %s (ct doctor checks the tools)" % luajit_hint())


_ORIG_RUN_LUAJIT = run_luajit


# ---------------------------------------------------------------- tool prerequisites (setup, doctor)

def luajit_hint(platform=None, which=shutil.which):
    """The command that installs LuaJIT on this platform. A hint, not a measured contract."""
    platform = platform or sys.platform
    if platform == "darwin":
        return "brew install luajit"
    if platform.startswith("win"):
        return "scoop install luajit"
    if which("apt-get"):
        return "sudo apt install luajit"
    return "the luajit package of your package manager"


def user_venv(env=None, platform=None):
    """The per-user Python environment ct setup creates. It sits outside every install, so a plugin update keeps it."""
    env = os.environ if env is None else env
    if (platform or sys.platform).startswith("win"):
        base = env.get("LOCALAPPDATA") or os.path.join(os.path.expanduser("~"), "AppData", "Local")
    else:
        base = env.get("XDG_DATA_HOME") or os.path.join(os.path.expanduser("~"), ".local", "share")
    return os.path.join(base, "checkthat", "venv")


def venv_python(venv, platform=None):
    return os.path.join(venv, "Scripts", "python.exe") if (platform or sys.platform).startswith("win") else os.path.join(venv, "bin", "python")


# The numbers of docs/agent-integration.md's ct-integration block. test_ct.AgentContract checks them against that block and the code (#336).
CONTRACT = {"doc": 12, "api": 5, "plan": max(rev for rev, _, _ in PLAN_NEEDS), "offline": 11, "ctx": 11}
CONTRACT_URL = "https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/agent-integration.md"
STAMP_RE = re.compile(r"^CheckThat integration: doc (\d+), api (\d+), plan (\d+), offline (\d+), ctx (\d+)\s*$", re.M)


def stamp_warnings(start=None):
    """Messages for an addon whose AGENTS.md (or CLAUDE.md) stamp is older than CONTRACT. Looks in the folder and each parent up to the
    one with .git, AGENTS.md first; outside a repository, only the folder itself, so a parent that holds other checkouts is never read.
    Silent without a stamp or when every number is current. Never raises: an unreadable file is skipped."""
    d = os.path.abspath(start or os.getcwd())
    dirs = [d]
    while not os.path.exists(os.path.join(dirs[-1], ".git")):
        parent = os.path.dirname(dirs[-1])
        if parent == dirs[-1]:
            dirs = [d]   # no repository above: read only where the command runs
            break
        dirs.append(parent)
    for d in dirs:
        for name in ("AGENTS.md", "CLAUDE.md"):
            try:
                with open(os.path.join(d, name), encoding="utf-8") as f:
                    m = STAMP_RE.search(f.read())
            except (OSError, UnicodeDecodeError):
                continue
            if m:
                behind = ["%s %d (toolkit %d)" % (k, int(n), CONTRACT[k]) for k, n in zip(("doc", "api", "plan", "offline", "ctx"), m.groups()) if int(n) < CONTRACT[k]]
                return ["%s says %s: older than this toolkit's integration contract. Follow %s to bring the addon up to date" % (name, ", ".join(behind), CONTRACT_URL)] if behind else []
    return []


def tools_version():
    """This tools bundle's version: VERSION in an installed bundle, the TOC's ## Version: in a checkout, else None."""
    for name in ("VERSION", os.path.join("CheckThat", "CheckThat_Vanilla.toc")):
        try:
            with open(os.path.join(ROOT, name), encoding="utf-8") as f:
                text = f.read()
            return (re.search(r"## Version:\s*(\S+)", text) or [None, text.strip()])[1] or None
        except OSError:
            pass
    return None


def tools_build():
    """The version with the source commit, such as 1.5.0+36e86780ed2e: two toolkits of one version can differ. A build from changed files
    ends in .modified. A bundle from before SOURCE_COMMIT, or one built without Git, says that the commit is unknown."""
    version = tools_version() or "(unknown version)"
    try:
        with open(os.path.join(ROOT, "SOURCE_COMMIT"), encoding="utf-8") as f:
            commit = f.read().strip()
    except OSError:
        commit = None
        if not os.path.isfile(os.path.join(ROOT, "VERSION")):  # a checkout
            from bundle import source_commit
            commit = source_commit(ROOT)
    m = re.fullmatch(r"([0-9a-f]{12})[0-9a-f]{28}( modified)?", commit or "")
    return version + ("+" + m[1] + (".modified" if m[2] else "") if m else " (source commit unknown)")

def base_python():
    """The interpreter a new environment is built from. Inside a venv (the launcher runs the per-user one) that is the base
    Python, never the venv's own, which ct setup is about to replace."""
    if sys.prefix == sys.base_prefix:
        return sys.executable
    names = ("python.exe",) if sys.platform.startswith("win") else ("python%d.%d" % sys.version_info[:2], "python3", "python")
    for folder in ((sys.base_prefix,) if sys.platform.startswith("win") else (os.path.join(sys.base_prefix, "bin"),)):
        for n in names:
            p = os.path.join(folder, n)
            if os.path.isfile(p):
                return p
    return getattr(sys, "_base_executable", None) or sys.executable


def setup_env(venv=None, python=None, run=subprocess.run, platform=None, rename=os.rename):
    """Creates the per-user environment with requirements.txt. It is built in a sibling folder and swapped in only after
    pip succeeds; a failed build or swap keeps the earlier environment. Standard library only: it runs before PyYAML exists.
    Returns (exit code, message)."""
    venv, python = venv or user_venv(platform=platform), python or base_python()
    parent = os.path.dirname(venv)
    os.makedirs(parent, exist_ok=True)
    tmp = tempfile.mkdtemp(prefix=".venv-new.", dir=parent)
    try:
        r = run([python, "-m", "venv", tmp], capture_output=True, text=True)
        if r.returncode != 0:
            return 1, "creating the Python environment failed (need Python 3 with venv): %s" % (r.stderr or r.stdout or "").strip()
        r = run([venv_python(tmp, platform), "-m", "pip", "install", "-q", "--disable-pip-version-check", "-r", os.path.join(ROOT, "requirements.txt")],
                capture_output=True, text=True)
        if r.returncode != 0:
            return 1, "installing PyYAML and jsonschema failed (need network access): %s" % (r.stderr or r.stdout or "").strip()
        old = None
        try:
            if os.path.exists(venv):
                old = tempfile.mkdtemp(prefix=".venv-old.", dir=parent)
                os.rmdir(old)   # a fresh name, so a leftover from an earlier run never blocks the rename
                rename(venv, old)
            rename(tmp, venv)   # pip runs as python -m pip, so no script path inside the environment depends on its folder
        except OSError as e:
            if old and os.path.exists(old) and not os.path.exists(venv):
                rename(old, venv)
            return 1, "replacing %s failed, the earlier environment is kept: %s" % (venv, e)
        tmp = None
        if old:
            shutil.rmtree(old, ignore_errors=True)
        return 0, "created %s with PyYAML and jsonschema; the ct launcher and the skills use it" % venv
    finally:
        if tmp:
            shutil.rmtree(tmp, ignore_errors=True)


def cmd_setup(prefix=None, venv=None, run=subprocess.run, env=None):
    """ct setup. Started from the per-user environment it replaces (the launcher prefers it), it runs again under the base
    Python, because Windows cannot rename a folder whose python.exe is running."""
    prefix, venv, env = prefix or sys.prefix, venv or user_venv(), os.environ if env is None else env
    if not env.get("CT_SETUP_BASE") and os.path.exists(venv) and os.path.realpath(prefix) == os.path.realpath(venv):
        return run([base_python(), os.path.abspath(__file__), "setup"], env=dict(env, CT_SETUP_BASE="1")).returncode
    code, msg = setup_env(venv)
    print(msg, file=sys.stderr if code else sys.stdout)
    return code


CLIENT_ALIAS = {"era": "classic-era", "forever": "forever-camelot"}   # mirrors Plan.CLIENT_ALIAS (#252)
UI_SOURCE_VARS = tuple(("CT_UI_SOURCE_" + cl.upper(), cl) for cl in CLIENT_ALIAS)

def ui_source_lines(env=None):
    """The optional Blizzard UI source of the offline fake client (CT_UI_SOURCE_ERA, CT_UI_SOURCE_FOREVER; docs/tools-guide.md): one line
    for each variable that is set, saying whether the folder holds Interface/AddOns/Blizzard_SharedXMLBase. Nothing is printed when none is set."""
    env = os.environ if env is None else env
    lines = []
    for var, client in UI_SOURCE_VARS:
        path = env.get(var)
        if not path:
            continue
        root = next((os.path.join(path, sub) for sub in ("Interface/AddOns", "AddOns", "")
                     if os.path.isfile(os.path.join(path, sub, "Blizzard_SharedXMLBase", "Blizzard_SharedXMLBase.toc"))), None)
        lines.append("  %s: %s%s" % (var, path, "" if root else " (no Blizzard_SharedXMLBase folder in it: the %s fake client ignores it)" % client))
    return lines

def level10_lines():
    """Whether offline levels 10 and 11 can run: the pinned Blizzard UI code of each client, or the command that sets it up."""
    try:
        import ui_source
    except ImportError as e:
        return ["  offline levels 10 and 11: cannot check Blizzard's UI code (%s)" % e]
    lines = []
    for client in CLIENT_ALIAS:
        try:
            lines.append("  offline levels 10 and 11, %s: Blizzard's UI code at %s" % (client, ui_source.ready([client])[client]))
        except (ValueError, OSError) as e:
            lines.append("  offline levels 10 and 11, %s: not ready. %s" % (client, e))
    return lines

def tools_lines(which=shutil.which, find_spec=importlib.util.find_spec, platform=None, cwd=None):
    """The tools section of ct doctor: the tools version, the Python in use and its packages, and LuaJIT, each miss with its fix."""
    lines = ["tools: CheckThat %s at %s" % (tools_build(), ROOT), "  python: %s" % sys.executable]
    missing = [pkg for mod, pkg in (("yaml", "PyYAML"), ("jsonschema", "jsonschema")) if find_spec(mod) is None]
    if missing:
        lines.append("  missing Python packages: %s. Run ct setup: it creates %s, which the launcher and the skills use" % (", ".join(missing), user_venv(platform=platform)))
    else:
        lines.append("  Python packages: PyYAML and jsonschema found")
    lj = which("luajit")
    lines.append("  luajit: %s" % lj if lj else "  luajit: not found. replay, replay-flow, offline, drift, test and coverage --harness need it. Install it with: %s" % luajit_hint(platform, which))
    lines += ui_source_lines() + level10_lines()
    lines += ["  warning: " + w for w in stamp_warnings(cwd)]
    return lines


CLIENTS = (("forever-camelot", "16000"), ("classic-era", "11507"))


def replay_flow(plan, hooks=None, requirements=None, verify_version=None, *, artifact=None, jobs=None):
    """Play a plan's steps in the fake client (tests/replay_plan.lua) the way a tester would, once for each client, and check that
    every step ran on at least one. Returns (exit code, text). Needs luajit and the bundle's tests/ files. Log lines the plan expects
    are written by the replay itself, so a pass proves the plan flow, not that the addon writes them (see lines_check)."""
    import tempfile
    if not os.path.exists(os.path.join(ROOT, "tests", "replay_plan.lua")):
        raise ValueError("replay-flow needs tests/replay_plan.lua (missing): reinstall the skill with make install-skill")
    errs = validate(plan, requirements)
    if errs:
        raise ValueError("the plan is not valid: " + "; ".join(errs))
    merged = merge_sections(plan)
    ids = [st["id"] for sec in merged["sections"] for st in sec["steps"]]
    text, code, ran = [], 0, set()
    with tempfile.TemporaryDirectory() as d:
        path = os.path.abspath(artifact) if artifact else os.path.join(d, "plan.ct")
        if not artifact:
            write_out(path, encode(merged) + "\n")
        def replay(client):
            name, iface = client
            if not any(not st.get("clients") or name in st["clients"] for sec in merged["sections"] for st in sec["steps"]):
                return None
            cmd = [os.path.join("tests", "replay_plan.lua"), path, os.path.abspath(hooks) if hooks else "-", iface]
            if verify_version is not None:
                cmd.extend(["-", verify_version, "verify"])
                if artifact:
                    cmd.append("coverage")
            return run_luajit(cmd, ROOT)

        for (name, _), r in by_client(CLIENTS, replay, jobs).items():
            if r is None:
                text.append("== %s\nno step is for this client" % name)
                continue
            out = r.stdout + r.stderr
            text.append("== %s\n%s" % (name, out))
            code = code or r.returncode
            if artifact:
                expected = {s["id"] for sec in merged["sections"] for s in sec["steps"]
                            if not s.get("clients") or name in s["clients"]}
                missing = expected - set(re.findall(r"^checked (\S+)$", out, re.M))
                if missing:
                    code = 1
                    text.append(f"PROBLEM: {name} did not replay " + ", ".join(sorted(missing)))
            ran.update(m.group(1) for m in re.finditer(r"^(\S+)\s+(?:pass|partial|fail|skip|unverified|pending)\b", out, re.M))
            if plan.get("purpose"):
                step_notes = {st["id"]: (st.get("notes") or "").strip() for sec in merged["sections"] for st in sec["steps"]}
                for m in re.finditer(r"^warning:\s+(\S+):\s+waited for a press while all required checks were already met", out, re.M):
                    sid = m.group(1)
                    if not step_notes.get(sid):
                        code = 1
                        text.append("PROBLEM: %s: manual step waited for a press while all required checks were met (make it auto: true or note the visual check in notes)" % sid)
    missing = [i for i in ids if i not in ran]
    if missing and verify_version is None:
        code = 1
        text.append("PROBLEM: no client ran %s" % ", ".join(missing))
    return code, "\n".join(text)


def literal_run(pat):
    """The longest run of plain characters a Lua pattern must contain, or "". A character before *, ? or - may be absent. ^ is an
    anchor only first and $ only last; elsewhere they are plain characters."""
    return max(literal_runs(pat) or [""], key=len)


def literal_runs(pat):
    """Every run of plain characters a Lua pattern must contain, in order and not empty (#344). See literal_run."""
    runs, cur, i, n = [], "", 0, len(pat)
    def end():
        nonlocal cur
        runs.append(cur); cur = ""
    while i < n:
        c = pat[i]
        if c == "^" and i == 0:
            i += 1; continue
        if c == "$" and i == n - 1:
            i += 1; continue
        if c == "%" and i + 1 < n:
            e = pat[i + 1]
            lit = None if e.isalnum() else e
            i += 2
        elif c == "[":
            j = i + 1
            if j < n and pat[j] == "^":
                j += 1
            if j < n and pat[j] == "]":
                j += 1
            while j < n and pat[j] != "]":
                j += 2 if pat[j] == "%" else 1
            i = min(j, n - 1) + 1
            lit = None
        elif c in "()":  # a capture's bounds take no quantifier
            i += 1; end(); continue
        elif c == ".":
            i += 1; lit = None
        else:
            lit = c; i += 1
        q = pat[i] if i < n else ""
        if lit is None or q in ("*", "?", "-"):
            end()
            if q in ("*", "?", "-", "+"):
                i += 1
            continue
        cur += lit
        if q == "+":
            i += 1; end()
    end()
    return [r for r in runs if r]


def asserted_lines(plan, runs=False):
    """[(step id, label, text to find in the addon source)] for each required log line and fact key a plan asserts. CheckThat's own
    lines ([ct] ...) are skipped; a fact is the addon's own when it names another addon than CheckThat. With runs, each item also
    holds (pattern, its literal runs) for a pattern, else None."""
    out = []
    logs = plan.get("logs") or {}
    names = plan_captures(plan)
    def unfilled(text, pattern=False):
        """A text with a capture's {name} in it: the value is the addon's own at run time, so look for the longest literal part (#225)."""
        if not names or not PLACEHOLDER.search(text):
            return text
        if pattern:
            return PLACEHOLDER.sub(lambda m: "." if m.group(1) in names else m.group(0), text)
        parts = re.split(r"\{(?:%s)\}" % "|".join(map(re.escape, sorted(names))), text)
        return max((p.strip() for p in parts), key=len)
    for sec in merge_sections(plan).get("sections", []):
        for st in sec.get("steps", []):
            for a in st.get("assertions") or []:
                if a.get("diagnostic") or a.get("absent"):
                    continue
                own = (logs.get(a.get("source")) or {}).get("global") == "CheckThatDB"
                items = (a.get("sequence") or [a]) if a.get("kind") in ("log", "log-sequence") else []
                for it in items:
                    text = unfilled(it.get("equals") or it.get("contains") or "")
                    pat = None
                    if not text and it.get("pattern"):
                        parts = literal_runs(unfilled(it["pattern"], True))
                        text, pat = max(parts or [""], key=len), (it["pattern"], parts)
                    if text.startswith("[ct] ") and own:
                        continue
                    out.append((st["id"], a.get("label") or text, text) + ((pat,) if runs else ()))
                if a.get("kind") == "fact" and a.get("key") and a.get("addon") != "CheckThat":
                    out.append((st["id"], a.get("label") or a["key"], a["key"]) + ((None,) if runs else ()))
    return out


def strip_comment(line):
    """line without a trailing -- comment; a -- inside a quoted string stays."""
    q, i = None, 0
    while i < len(line):
        c = line[i]
        if q:
            if c == "\\":
                i += 1
            elif c == q:
                q = None
        elif c in "\"'":
            q = c
        elif line.startswith("--", i):
            return line[:i].rstrip()
        i += 1
    return line

def addon_source(src):
    """The addon's Lua text without comments, libraries and tests (a line in a test or a comment is not a line the addon writes)."""
    blob = []  # one string for each file
    for dp, dn, fn in os.walk(src):
        dn[:] = [d for d in dn if d.lower() not in ("libs", "tests", "test")]
        for f in sorted(fn):
            if f.endswith(".lua"):
                with open(os.path.join(dp, f), encoding="utf-8", errors="replace") as h:
                    text = h.read()
                text = re.sub(r"--\[(=*)\[.*?\]\1\]", "", text, flags=re.S)
                blob.append("\n".join(strip_comment(l) for l in text.splitlines() if not l.lstrip().startswith("--")))
    return [b.replace('\\"', '"') for b in blob]


FORMAT_CONV = re.compile(r"%%|%[-+ #0]*\d*(?:\.\d+)?[cdiouxXeEfgGqsaA]")
LUA_STRING = re.compile(r'"((?:[^"\\\n]|\\.)*)"|' + r"'((?:[^'\\\n]|\\.)*)'")
STR_CONV = ("%s",)  # the token for a %s or %q conversion; None is any other conversion

def quoted_values(f):
    """The quoted strings of one file that hold no format conversion and are 3 characters or longer: the values a %s may print."""
    out = set()
    for m in LUA_STRING.finditer(f):
        s = m.group(1) if m.group(1) is not None else m.group(2)
        if len(s) >= 3 and not FORMAT_CONV.search(s.replace("%%", "")):
            out.add(s)
    return out

def format_tokens(files):
    """Each quoted Lua string with a string.format conversion, as a list of characters, STR_CONV for each %s or %q and None for
    each other conversion; %% becomes a percent sign."""
    out = []
    for f in files:
        for m in LUA_STRING.finditer(f):
            s = m.group(1) if m.group(1) is not None else m.group(2)
            if not FORMAT_CONV.search(s.replace("%%", "")):
                continue
            toks, last = [], 0
            for c in FORMAT_CONV.finditer(s):
                toks += list(s[last:c.start()])
                conv = c.group(0)
                toks.append("%" if conv == "%%" else STR_CONV if conv[-1] in "sq" else None)
                last = c.end()
            out.append(toks + list(s[last:]))
    return out

def value_starts(text, values):
    """For each position of text, the lengths of the values that start there."""
    starts = {}
    for v in values:
        i = text.find(v)
        while i >= 0:
            starts.setdefault(i, []).append(len(v))
            i = text.find(v, i + 1)
    return starts

FORMAT_LITERAL_MIN = 8  # the same floor as the word-run rule
FORMAT_VALUE_LITERAL_MIN = 3  # a line proven with values still needs this much of the format string's own text

def format_match(text, toks, values=(), starts=None):
    """True when text is part of some string the format string toks can produce, and the source proves enough of it. Two ways:
    - At least FORMAT_LITERAL_MIN of its characters, and at least half of them, come from the format string's own literal text, with
      each conversion read as any text (so one placeholder cannot swallow the rest).
    - Every character is proven (#342): it is the format string's literal text, at least FORMAT_VALUE_LITERAL_MIN of it, or a %s or %q
      whose whole text equals one of values (the quoted strings of the format string's file, such as "cancel" for "popup: %s").
      The line is at least FORMAT_LITERAL_MIN long. A conversion may also print nothing.
    Dynamic programming over (characters read, next token), keeping the most literal characters; the text may start at any token and
    stop at any token. starts is value_starts(text, values), when the caller has it."""
    n, L = len(toks), len(text)
    conv = lambda t: t is None or t is STR_CONV
    # any text for a conversion: a state is the next token, with the most literal characters on any path to it
    def close(states):
        for p in range(n):  # a conversion may also stand for no text
            if p in states and conv(toks[p]) and states.get(p + 1, -1) < states[p]:
                states[p + 1] = states[p]
        return states
    states = close({p: 0 for p in range(n + 1)})
    for ch in text:
        nxt = {}
        for p, k in states.items():
            if p < n and conv(toks[p]) and nxt.get(p, -1) < k:
                nxt[p] = k
            elif p < n and toks[p] == ch and nxt.get(p + 1, -1) < k + 1:
                nxt[p + 1] = k + 1
        if not nxt:
            break
        states = close(nxt)
    else:
        nxt = states
    if nxt and max(states.values()) >= max(FORMAT_LITERAL_MIN, (L + 1) // 2):
        return True
    if L < FORMAT_LITERAL_MIN:
        return False
    starts = value_starts(text, values) if starts is None else starts
    if not starts:
        return False
    # every character proven: a conversion prints a whole value or nothing
    dp = [[-1] * (n + 1) for _ in range(L + 1)]
    dp[0] = [0] * (n + 1)
    for i in range(L + 1):
        for p in range(n):
            k, t = dp[i][p], toks[p]
            if k < 0:
                continue
            if conv(t):
                if dp[i][p + 1] < k:
                    dp[i][p + 1] = k
                if t is STR_CONV:
                    for ln in starts.get(i, ()):
                        if dp[i + ln][p + 1] < k:
                            dp[i + ln][p + 1] = k
            elif i < L and t == text[i] and dp[i + 1][p + 1] < k + 1:
                dp[i + 1][p + 1] = k + 1
    return max(dp[L]) >= FORMAT_VALUE_LITERAL_MIN

def run_end(run, toks, pos, starts):
    """The first token after the earliest place at or after token pos where toks can print run, or None. A conversion prints any text,
    or a whole value (starts is value_starts(run, the file's values)) for a %s or %q. At least one character, and half the run, must be
    the token list's own literal text or such a value."""
    n, L = len(toks), len(run)
    conv = lambda t: t is None or t is STR_CONV
    dp = [{} for _ in range(L + 1)]  # characters read -> {next token: (proven characters, literal characters)}
    def put(i, p, v):
        if dp[i].get(p, (-1, -1)) < v:
            dp[i][p] = v
    for p in range(pos, n + 1):
        put(0, p, (0, 0))
    for i in range(L + 1):
        for p in range(pos, n):  # a conversion may also print nothing
            if p in dp[i] and conv(toks[p]):
                put(i, p + 1, dp[i][p])
        if i == L:
            break
        for p, (s, l) in list(dp[i].items()):
            if p >= n:
                continue
            t = toks[p]
            if conv(t):
                put(i + 1, p, (s, l))
                if t is STR_CONV:
                    for ln in starts.get(i, ()):
                        if i + ln <= L:
                            put(i + ln, p + 1, (s + ln, l))
            elif t == run[i]:
                put(i + 1, p + 1, (s + 1, l + 1))
    ok = [p for p, (s, l) in dp[L].items() if l >= 1 and 2 * s >= L]
    return min(ok) if ok else None

def runs_in_order(runs, units):
    """True when one unit holds every run in order. A unit is (source line, its tokens or None, the file's quoted values): the line
    is tried as plain text first, then, when it holds a format conversion, as tokens (see run_end)."""
    for line, toks, values in units:
        i = 0
        for r in runs:
            j = line.find(r, i)
            if j < 0:
                break
            i = j + len(r)
        else:
            return True
        if toks is None:
            continue
        p = 0
        for r in runs:
            p = run_end(r, toks, p, value_starts(r, values))
            if p is None:
                break
        else:
            return True
    return False

def line_tokens(line):
    """A source line as format tokens (see format_tokens), or None when it holds no conversion."""
    if not FORMAT_CONV.search(line.replace("%%", "")):
        return None
    toks, last = [], 0
    for c in FORMAT_CONV.finditer(line):
        toks += list(line[last:c.start()])
        conv = c.group(0)
        toks.append("%" if conv == "%%" else STR_CONV if conv[-1] in "sq" else None)
        last = c.end()
    return toks + list(line[last:])

ALTERNATION = re.compile(r"\([^()]*\|[^()]*\)")

def lines_check(plan, src, all_runs=False, partial=None):
    """Which asserted log lines and fact keys no Lua file of the addon contains. The whole line is tried first. A line built from a
    format string, a concatenation or two strings (a log tag and its message) matches when the tag sits in quotes in a file that holds most of the
    message's words, so a miss is a warning to check by hand, not proof. Returns (found, missing).
    A pattern is tried by its longest literal run. When it has more runs, one source line must also hold all of them in order (#344),
    a format conversion standing for the pattern's wildcards; a leading [tag] may instead be a quoted tag in that line's file. A
    pattern found only by its longest run goes into partial (a list, when given), and into missing with all_runs."""
    files = addon_source(src)
    formats = [(format_tokens([f]), quoted_values(f)) for f in files]  # per file: its format strings and its quoted values
    found, missing = [], []
    def present(text):
        text = text.strip()
        if text.startswith("entry."):  # an entry registered by name is reported as entry.<name>
            text = text[len("entry."):]
        if len(text) >= 3 and any(text in f for f in files):
            return True
        for toks, values in formats:  # built with string.format around a placeholder (#224, #342)
            if toks:
                starts = value_starts(text, values)
                if any(format_match(text, t, starts=starts) for t in toks):
                    return True
        m = re.match(r"^\[([^\]]+)\] ?(.*)$", text, re.S)
        if not m:
            # built at run time, such as "test command: " .. kind or "%d items found": try runs of words of 8 characters or more,
            # longest first, so a prefix (the old rule) is tried before a run that starts later
            words = text.split(" ")
            for n in range(len(words) - 1, 0, -1):
                for i in range(len(words) - n + 1):
                    run = " ".join(words[i:i + n]).strip(" :=,")
                    if len(run) >= 8 and any(run in f for f in files):
                        return True
            return False
        tag, rest = m.group(1), m.group(2).strip()
        words = re.findall(r"[A-Za-z]{4,}", rest)
        for f in files:
            if '"%s"' % tag in f or "'%s'" % tag in f:
                if not words or sum(w in f for w in words) * 2 >= len(words):
                    return True
        return False
    units = None
    def every_run(runs):
        nonlocal units
        if units is None:
            units = [[(l, line_tokens(l), values) for l in f.split("\n")] for f, (_, values) in zip(files, formats)]
        runs = list(runs)
        m = re.match(r"^\[([^\]]+)\] ?", runs[0])
        for f, fu in zip(files, units):
            if runs_in_order(runs, fu):
                return True
            if m and ('"%s"' % m.group(1) in f or "'%s'" % m.group(1) in f):
                rest = [runs[0][m.end():]] + runs[1:]
                if runs_in_order([r for r in rest if r], fu):
                    return True
        return False
    for sid, label, text, pat in asserted_lines(plan, runs=True):
        item = (sid, label, text)
        if not present(text):
            missing.append(item)
        elif pat and len(pat[1]) > 1 and not every_run(pat[1]):
            if partial is not None:
                partial.append(item)
            (missing if all_runs else found).append(item)
        else:
            found.append(item)
    return found, missing


# ---------------------------------------------------------------- offline entry runner

def census_manifests(folder=None):
    """The census manifests (tests/manifests/*.json, see docs/contracts.md): a list of dicts. A file that does not parse is skipped."""
    import glob
    out = []
    folder = folder or os.environ.get("CT_TEST_MANIFESTS") or os.path.join(ROOT, "tests", "manifests")
    for p in sorted(glob.glob(os.path.join(folder, "*.json"))):
        try:
            with open(p, encoding="utf-8") as f:
                m = json.load(f)
        except (OSError, ValueError):
            continue
        if isinstance(m, dict) and isinstance(m.get("globals"), dict):
            out.append(m)
    return out


def nil_read_report(interface, names, manifests, build=None):
    """The text of the nil-read report. Returns (text, build or None). With no manifest for the interface it is one sorted list;
    with one (or --build) it splits the names by that build's census; with several and no build it says so and stays unclassified."""
    names = sorted(set(names))
    head = "Globals read as nil in this run (interface %s):" % interface
    pool = [m for m in manifests if m.get("interface") == interface]
    if build is not None:
        pool = [m for m in pool if str(m.get("build")) == str(build)]
        if not pool:
            raise ValueError("no census manifest for build %s with interface %s" % (build, interface))
    notes = []
    if len(pool) > 1:
        notes.append("Interface %s matches multiple builds. Showing unclassified names." % interface)
        pool = []
    m = pool[0] if pool else None
    if not names:
        return "\n".join([head + " none"] + notes) + "\n", m["build"] if m else None
    if not m:
        return "\n".join([head, "  " + " ".join(names)] + notes) + "\n", None
    insecure = m.get("insecure") or {}
    present = [n for n in names if n in m["globals"]]
    byaddon = [n for n in names if n not in m["globals"] and n in insecure]
    absent = [n for n in names if n not in m["globals"] and n not in insecure]
    lines = [head]
    if present:
        lines.append("  Present in census for build %s: %s" % (m["build"], " ".join(present)))
    if byaddon:
        lines.append("  Set by addon code in census for build %s: %s" % (m["build"], " ".join(byaddon)))
    if absent:
        lines.append("  Absent from census for build %s: %s" % (m["build"], " ".join(absent)))
    return "\n".join(lines) + "\n", m["build"]


OFFLINE_LEVEL_WARNING = ("warning: the offline block has no level, so it runs at level 1 (interface 11507, issecurevariable false). "
                         "Add level: 11 for the newer answers: the client's real build and secure names, its own functions and "
                         "frame methods, the game's load order (saved variables, login events, reload), its event list, "
                         "timers on a virtual clock (wait steps), the taint of game globals, frames that answer as the "
                         "game's do (getters, OnUpdate, combat events, addon metadata), the addon's dependencies and XML "
                         "frames, default answers for the character and the client, typed defaults for documented "
                         "functions, and Blizzard's frame state and Lua helpers.")


def offline_plan(plan, addons, requirements=None, info=None, client=None, *, target=None, pin_ui_source=False, ui_helpers=()):
    """Run a plan's offline block in tools/entry_runner.lua. addons is the folder that holds the addon checkouts; the plan's
    toc resolves inside it and may not leave it, so a shared plan cannot pick Lua from elsewhere. It still runs that addon's
    Lua with your permissions: run only addons you trust. requirements is what plan_requirements gives, for covers.
    Returns items {step, label, result: pass|fail, why}. Needs luajit. A dict passed as info gets the run's interface and nilReads.
    client ("era" or "forever") runs the block with the TOC of offline.tocs for that client instead of offline.toc."""
    import tempfile
    if not os.path.exists(os.path.join(ROOT, "tests", "harness.lua")):
        raise ValueError("offline needs tests/harness.lua (missing): reinstall the skill with make install-skill")
    errs = validate(plan, requirements)
    if errs:
        raise ValueError("the plan is not valid: " + "; ".join(errs))
    block = plan.get("offline")
    if not block:
        raise ValueError("the plan has no offline block")
    root = os.path.realpath(addons)
    toc_name = block["toc"]
    if client:
        toc_name = (block.get("tocs") or {}).get(client)
        if not toc_name:
            raise ValueError("the offline block has no tocs.%s. Its offline.toc is %s: run without --client to use it, or add tocs.%s: %s under offline.tocs" % (client, block["toc"], client, block["toc"]))
    toc = os.path.realpath(os.path.join(root, toc_name))
    if os.path.commonpath([root, toc]) != root:
        raise ValueError("toc %s leaves the addons folder %s" % (toc_name, addons))
    if not os.path.isfile(toc):   # without this the runner loads no TOC and blames the saved variables (#338)
        raise ValueError("%s %s was not found under --addons %s. --addons is the folder the path starts from: by default the folder above "
                         "this repository, or above the current folder for an installed copy. Run from the folder the path starts from with "
                         "--addons ., or make the path start from the addon repository (MyAddon/MyAddon_Vanilla.toc)"
                         % ("offline.tocs." + client if client else "offline.toc", toc_name, addons))
    spec = dict(block, toc=toc, uiHelpers=ui_helpers)
    # A plan cannot supply its own evidence or borrow it from a different TOC.
    spec.pop("absenceRules", None)
    if target and target.get("absenceRules") and os.path.realpath(target["toc"]) == toc:
        spec["absenceRules"] = target["absenceRules"]
    if block.get("recordings"):   # the addon's own recordings folder (#214), held inside the addons folder like the toc
        rec = os.path.realpath(os.path.join(root, block["recordings"]))
        if os.path.commonpath([root, rec]) != root:
            raise ValueError("recordings %s leaves the addons folder %s" % (block["recordings"], addons))
        spec["recordings"] = rec
    if block.get("hooks"):   # the addon's own Lua hooks file (#273), held inside the addons folder like the toc
        hooks = os.path.realpath(os.path.join(root, block["hooks"]))
        if os.path.commonpath([root, hooks]) != root:
            raise ValueError("hooks %s leaves the addons folder %s" % (block["hooks"], addons))
        spec["hooks"] = hooks
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "spec.json")
        with open(path, "w", encoding="utf-8") as f:
            f.write(json.dumps(spec))
        cmd = [os.path.join(ROOT, "tools", "entry_runner.lua"), path]
        env = pin = None
        if target:
            selected = target["interface"]
            cmd.extend([str(selected), target["addon"]])
        elif client or pin_ui_source:
            # A shared TOC can list several interfaces. Unqualified runs use the first.
            interfaces = toc_interfaces(toc)
            selected = next((n for n in interfaces if not client or toc_client(n) == client), 0)
            if selected and (pin_ui_source or len(interfaces) > 1):
                cmd.append(str(selected))
        if pin_ui_source:
            import ui_source
            if (block.get("level") or 1) < 9:
                raise ValueError("--ui-source requires an offline block at level 9, 10 or 11")
            track = toc_client(selected)
            if not track or (client and track != client):
                raise ValueError(f"{toc_name} has no interface for {client or 'Era or Forever'}")
            pin = ui_source.verified_pins([track])[track]
            key = "CT_UI_SOURCE_" + track.upper()
            env = {**os.environ, key: os.path.realpath(os.environ[key])}
        elif (block.get("level") or 1) >= 10:   # level 10 always runs Blizzard's own UI code
            import ui_source
            if not (target or client):
                selected = next(iter(toc_interfaces(toc)), 0)
            track = toc_client(selected)
            if not track or (client and track != client):
                raise ValueError("%s has no interface for %s, and offline level %s needs one" % (toc_name, client or "Era or Forever", block["level"]))
            env = {**os.environ, "CT_UI_SOURCE_" + track.upper(): ui_source.ready([track], block["level"])[track]}
            pin = ui_source.PINS[track][1]
        r = run_luajit(cmd, ROOT, env=env)
        if (block.get("level") or 1) >= 10:
            ui_source.unchanged(track, env["CT_UI_SOURCE_" + track.upper()])
    try:
        res = json.loads(r.stdout)
    except ValueError:
        raise RuntimeError((r.stderr or r.stdout).strip() or "the runner printed nothing")
    if info is not None:
        if pin:
            info["uiSourcePin"] = pin
        if target:
            info["absenceEvidence"] = res.get("absenceEvidence") or {}
            info.update(build=res.get("build"), measuredCalls=res.get("measuredCalls") or {},
                        mockAnswers=res.get("mockAnswers") or {}, interactions=res.get("interactions", 0),
                        freshSavedReads=sorted(res.get("freshSavedReads") or {}),
                        chosenDefaults=sorted(res.get("chosenDefaults") or {}),
                        guessedKeys=as_list(res.get("guessedKeys")), handledErrors=as_list(res.get("handledErrors")))
        if (block.get("level") or 1) >= 11:
            info["chosenDefaults"] = sorted(res.get("chosenDefaults") or {})
        info["windowAnswers"] = window_names(res.get("windowAnswers") or {}, info.get("chosenDefaults") or ())
        if "uiSourceProviders" in res:
            info["uiSourceProviders"] = res["uiSourceProviders"]
        info["interface"] = res.get("interface")
        info["needsLevel10"] = as_list(res.get("needsLevel10"))
        info["nilReads"] = list((res.get("nilReads") or {}).values()) if isinstance(res.get("nilReads"), dict) else list(res.get("nilReads") or [])
        info["emptyCalls"] = as_list(res.get("emptyCalls"))
        info["warnings"] = as_list(res.get("warnings"))
    items = []
    for s in res["steps"]:
        g = s.get("group")
        if g:  # a step of a group: offline.G.N, labelled "group label: step label"
            group = block["groups"][g - 1]
            given = group["steps"][s["step"] - 1].get("label") if s["step"] else None
            label = "%s: %s" % (group.get("label") or "group %d" % g, given or "%s %d" % (s["kind"], s["step"]))
            step_id = "offline.%d.%d" % (g, s["step"])
        else:
            given = block["steps"][s["step"] - 1].get("label") if s["step"] else None
            label = given or "%s %d" % (s["kind"], s["step"])
            step_id = "offline.%d" % s["step"]
        items.append({"step": step_id, "label": label, "result": "pass" if s["ok"] else "fail", "why": s.get("detail") or ""})
    if not res["ok"] and not any(i["result"] == "fail" for i in items):
        items.append({"step": "offline.0", "label": "run", "result": "fail", "why": "a step produced no result"})
    if pin_ui_source and (res.get("interface") != selected or not _pos(res.get("uiSourceProviders"))
                          or any(e.get("uiSourceError") for e in as_list(res.get("emptyCalls")))):
        items.append(dict(step="offline.source", label="Blizzard UI", result="fail",
                          why=f"{track} requires Blizzard UI providers without source errors on every load"))
    return items


def toc_interfaces(path):
    """The ## Interface: numbers of a TOC file (a comma list gives several), or [] when it names none."""
    with open(path, encoding="utf-8-sig", errors="replace") as f:
        for line in f:
            m = re.match(r"##\s*Interface\s*:\s*(.*)", line)
            if m:
                return [int(n) for n in re.findall(r"\d+", m.group(1))]
    return []

# The TOC suffixes each modelled client reads first (CheckThat ships _Vanilla and _Camelot).
TOC_SUFFIXES = {"era": ("vanilla", "classic"), "forever": ("camelot",)}
TEST_TIMEOUT = 300   # seconds for one test on one client: a test that never ends fails instead of hanging ct test

def test_timeout():
    """TEST_TIMEOUT, or the seconds in CT_TEST_TIMEOUT."""
    text = os.environ.get("CT_TEST_TIMEOUT")
    if not text:
        return TEST_TIMEOUT
    if not re.fullmatch(r"[1-9][0-9]{0,4}", text):
        raise ValueError("CT_TEST_TIMEOUT must be a whole number of seconds from 1 to 99999 (it is %s)" % text)
    return int(text)

def toc_client(n):
    """The client the fake client models for an interface number: Era 10000-15999, Forever 16000-19999, otherwise None."""
    return "era" if 10000 <= n < 16000 else "forever" if 16000 <= n < 20000 else None

def addon_tocs(folder):
    """{client: {"toc", "interface", "addon"}} for the TOCs in an addon folder. The interface decides the client; a comma list counts
    for each number. The addon's name is the folder's when a TOC is named after it, else the name all TOC names share (a checkout's
    folder may differ). When TOCs compete for a client, a suffix the client reads (_Vanilla, _Camelot) wins, then any suffix, then the
    plain name, then name order. Raises ValueError when the TOC names share no addon name."""
    tocs = [n for n in sorted(os.listdir(folder)) if n.lower().endswith(".toc") and os.path.isfile(os.path.join(folder, n))]
    stems = [n[:-4] for n in tocs]
    if not stems:
        return {}
    def fits(name):
        return all(s.lower() == name.lower() or (s.lower().startswith(name.lower()) and s[len(name)] in "_-") for s in stems)
    base = os.path.basename(os.path.normpath(folder))
    name = base if fits(base) else os.path.commonprefix(stems).rstrip("_-")
    if not name or not fits(name):
        raise ValueError("the TOC files in %s (%s) share no addon name: name them after the addon, such as MyAddon_Vanilla.toc" % (folder, ", ".join(tocs)))
    out = {}
    for toc, stem in zip(tocs, stems):
        suffix = stem[len(name) + 1:].lower()
        for n in toc_interfaces(os.path.join(folder, toc)):
            cl = toc_client(n)
            if not cl:
                continue
            rank = 2 if suffix in TOC_SUFFIXES[cl] else 1 if suffix else 0
            if cl not in out or rank > out[cl][0]:
                out[cl] = (rank, {"toc": os.path.join(folder, toc), "interface": n, "addon": name})
    return {cl: v for cl, (_, v) in out.items()}

# A file that names ct.test (as a word: not subject.test) is a ct test file; any other test file is for another runner.
CT_TEST_NAMED = re.compile(r"(?<![\w.])ct\.test\b")

def as_list(v):
    """A runner list: the Lua JSON encoder writes an empty table as {}, so an empty list can come back as a dict."""
    return v if isinstance(v, list) else []


def merge_empty_calls(old, new):
    """Adds the counts of new to old ({name, count, args?} lists, #372); the first call's arguments stay.
    defaulted stays True only when every merged call was defaulted (an unmodeled stub call is never masked)."""
    by = {e["name"]: dict(e) for e in old}
    for e in new:
        if e["name"] in by:
            by[e["name"]]["count"] += e.get("count", 0)
            if not e.get("defaulted"):
                by[e["name"]].pop("defaulted", None)
        else:
            by[e["name"]] = dict(e)
        if e.get("uiSourceError"):
            by[e["name"]]["uiSourceError"] = True
            if e.get("at"):
                by[e["name"]].setdefault("at", e["at"])
    for row in by.values():
        if row.get("uiSourceError"):
            row.pop("args", None)
            row.pop("defaulted", None)
    return [by[n] for n in sorted(by)]


def plain_args(e):
    """The first call's arguments as a list, or None when they were not plain. An empty Lua table comes back as {}."""
    args = e.get("args")
    if isinstance(args, dict) and not args:
        return []
    return args if isinstance(args, list) else None


def call_text(e):
    """A call as Lua text from an emptyCalls entry: GetCVar("minimapZoom"), or the bare name when its arguments were not plain."""
    args = plain_args(e)
    if args is None:
        return e["name"] + "(...)"
    def lit(v):
        if isinstance(v, bool):
            return "true" if v else "false"
        if isinstance(v, (int, float)):
            return str(int(v)) if float(v).is_integer() else repr(v)
        return json.dumps(v, ensure_ascii=False)   # the text as it is: CTProbe reads no escape
    return "%s(%s)" % (e["name"], ", ".join(lit(v) for v in args))


def empty_call_report(calls):
    """The advisory "answered nothing" list (#372): game functions the addon called that the fake client has no answer for."""
    if not calls:
        return ""
    failed = [e for e in calls if e.get("uiSourceError")]
    calls = [e for e in calls if not e.get("uiSourceError")]
    lines = ["UI source failed for %s (%dx)%s. Check the local UI files and fixture state."
             % (e["name"], e["count"], " at " + e["at"] if e.get("at") else "")
             for e in failed]
    if calls:
        lines.append("answered nothing: %d game function(s) the fake client has no answer for. Mock them, or record them in game (ct recordings --suggest):" % len(calls))
    for e in sorted(calls, key=lambda e: (-e.get("count", 0), e["name"])):
        # Level 9 (#385): a typed default answered it (0, false or ""), so the test may pass on a chosen value.
        mark = "  (typed default)" if e.get("defaulted") else ""
        lines.append("  %-50s %4dx  first: %s%s" % (e["name"], e.get("count", 0), call_text(e), mark))
    return "\n".join(lines) + "\n"


# What CTProbe's /ctp record accepts (tools/ctprobe/CTProbe/Recorder.lua QUERY and ACTS): the last part of the name reads as a query.
PROBE_QUERY = re.compile(r"(?:[A-Za-z_]\w*\.)*(?:Get|Is|Has|Can|Num|Unit)[A-Z]\w*", re.ASCII)
PROBE_ACTS = {"GetQuestReward"}


def probe_lines(calls):
    """The /ctp record lines for the calls CTProbe can record (plain arguments, a query name, no player unit). Returns (lines, left out)."""
    lines, left = [], []
    for e in calls:
        name = e["name"]
        if e.get("uiSourceError"):
            left.append((name, "local UI source failed")); continue
        last = name.rsplit(".", 1)[-1]
        if name.startswith("widgetMethods."):
            left.append((name, "widget methods need an object and cannot be recorded as global functions")); continue
        if not PROBE_QUERY.fullmatch(name) or last in PROBE_ACTS:
            left.append((name, "CTProbe records only read-only calls (Get, Is, Has, Can, Num or Unit names)")); continue
        args = plain_args(e)
        if args is None or any(not isinstance(v, (str, int, float)) for v in args):
            left.append((name, "its first call had arguments that are not plain numbers, text or booleans")); continue
        if any(isinstance(v, float) and (not math.isfinite(v) or not v.is_integer() and "e" in repr(v)) for v in args):
            left.append((name, "CTProbe needs plain decimal numbers")); continue
        if any(isinstance(v, str) and ('"' in v or "\\" in v or any(ord(c) < 32 for c in v)) for v in args):
            left.append((name, "an argument holds a quote, a backslash or a control character, which /ctp record cannot take")); continue
        if any(isinstance(v, str) and v.lower() in ("player", "pet") for v in args):
            left.append((name, "it reads your own character, which recordings leave out: mock it")); continue
        lines.append("/ctp record " + call_text(e))
    return lines, left


def by_client(clients, work, jobs=None):
    """Start independent clients together. Collect in selection order and fail if any worker raises."""
    from concurrent.futures import ThreadPoolExecutor
    selected = tuple(dict.fromkeys(clients))
    if len(selected) < 2 or jobs == 1:
        return {client: work(client) for client in selected}
    with ThreadPoolExecutor(max_workers=min(jobs or len(selected), len(selected))) as pool:
        return dict(zip(selected, pool.map(work, selected)))


def test_workers(jobs, tasks, clients=()):
    if jobs is not None:
        workers = jobs
    else:
        try:
            avail = len(os.sched_getaffinity(0))
        except (AttributeError, OSError):
            avail = os.cpu_count() or 1
        workers = max(len(clients), min(avail, 8))
    return max(1, min(workers, len(tasks)))


def _bin_cache_stamps(cl, ui_src):
    """Exact stat-based SHA-256 stamps for tools/bin_cache.lua so stale binary cache entries are never read."""
    stamps = {"root": ROOT}

    def hash_paths(h, rel_paths):
        for rel in rel_paths:
            full = os.path.join(ROOT, rel)
            try:
                st = os.stat(full)
                h.update(("%s:%d:%d\n" % (rel, st.st_size, st.st_mtime_ns)).encode("utf-8"))
            except OSError:
                h.update(("%s:missing\n" % rel).encode("utf-8"))

    sh = hashlib.sha256()
    surf_files = [
        "tools/clients/%s.json" % cl,
        "tools/clients/frame-fields.json",
        "tools/clients/frame-layout.json",
        "tools/clients/font-colors.json",
        "tools/clients/slice-layouts.json",
        "tools/clients/templates.json",
        "tools/clients/widget-returns.json",
        "tests/harness.lua",
    ]
    if cl == "forever":
        surf_files.append("tools/clients/player-choice.json")
    hash_paths(sh, surf_files)
    stamps["surface:" + cl] = sh.hexdigest()

    ch = hashlib.sha256()
    hash_paths(ch, ["tools/lua51_check.lua", "tools/secret_guard.lua", "tools/entry_runner.lua"])
    stamps["tocCompiler"] = ch.hexdigest()

    if ui_src:
        ui_folder = str(ui_src)
        addons_root = None
        for sub in ("/Interface/AddOns", "/AddOns", ""):
            if os.path.isfile(ui_folder + sub + "/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"):
                addons_root = ui_folder + sub
                break
        if addons_root:
            uh = hashlib.sha256()
            uh.update(("folder:%s\nroot:%s\n" % (ui_folder, addons_root)).encode("utf-8"))
            hash_paths(uh, [
                "tests/fake_uisource.lua",
                "tests/fake_xml.lua",
                "tests/fake_stock.lua",
                "tests/harness.lua",
                "tools/lua51_check.lua",
            ])
            entries = []
            stack = [addons_root]
            prefix_len = len(addons_root) + 1
            while stack:
                cur = stack.pop()
                try:
                    with os.scandir(cur) as it:
                        for entry in it:
                            if entry.is_dir(follow_symlinks=False):
                                stack.append(entry.path)
                            else:
                                nm = entry.name.lower()
                                if nm.endswith((".lua", ".xml", ".toc")):
                                    st = entry.stat(follow_symlinks=False)
                                    entries.append((entry.path[prefix_len:], st.st_size, st.st_mtime_ns))
                except OSError:
                    pass
            entries.sort()
            for rel, sz, mt in entries:
                uh.update(("%s:%d:%d\n" % (rel, sz, mt)).encode("utf-8"))
            stamps["uiSource:" + cl] = uh.hexdigest()
            stamps["uiSourceRoot:" + cl] = addons_root
            stamps["uiSourceFolder:" + cl] = ui_folder
    return stamps


def prune_cache(folder, days=14, limit=1 << 30):
    """Remove the old entries of the cache, then the oldest ones above limit bytes: each edit of an addon file adds one, and an entry in
    use is only made again. One checkout of the tools needs about 70 MB for both clients."""
    oldest = time.time() - days * 86400
    kept, total = [], 0
    with contextlib.suppress(OSError):
        for entry in os.scandir(folder):
            with contextlib.suppress(OSError):
                if not entry.is_file(follow_symlinks=False):
                    continue
                st = entry.stat()
                if st.st_mtime < oldest:
                    os.remove(entry.path)
                elif entry.name.endswith(".bin"):  # addon_snapshots needs a .json file to stay between its check and its use
                    kept.append((st.st_mtime, st.st_size, entry.path))
                    total += st.st_size
    for _, size, path in sorted(kept):
        if total <= limit:
            break
        try:
            os.remove(path)
        except FileNotFoundError:  # another run removed it first
            pass
        except OSError:  # open in another process on Windows
            continue
        total -= size


def addon_snapshots(directory, clients, cache_dir=None):
    # Only recordedGaps in tests/harness.lua consumes this bundle during addon tests.
    src_path = os.path.join(ROOT, "tools/clients/measured-gaps.json")
    if cache_dir:
        st = os.stat(src_path)
        tag = hashlib.sha256(("%d:%d" % (st.st_size, st.st_mtime_ns)).encode("utf-8")).hexdigest()[:12]
        cached = {name: os.path.join(cache_dir, "gaps_%s_%s.json" % (name, tag)) for name in clients}
        if not all(os.path.isfile(p) for p in cached.values()):
            os.makedirs(cache_dir, exist_ok=True)
            with open(src_path, encoding="utf-8") as f:
                bundle = json.load(f)["clients"]
            for name, dst in cached.items():
                data = bundle[name]
                groups = {key: data["gaps"][key] for key in ("I6", "S3", "S4", "S5", "S13") if key in data["gaps"]}
                snapshot = {"clients": {name: {"build": data["build"], "gaps": groups}}}
                tmp = "%s.%d.tmp" % (dst, os.getpid())
                with open(tmp, "w", encoding="utf-8") as f:
                    f.write(json.dumps(snapshot, separators=(",", ":"), allow_nan=False))
                os.replace(tmp, dst)
        # Expose per-run paths inside directory so callers' temporary-file cleanup expectations hold.
        paths = {}
        for name, src in cached.items():
            dst = os.path.join(directory, name + ".json")
            try:
                os.link(src, dst)
            except OSError:
                shutil.copy2(src, dst)
            paths[name] = dst
        return paths
    with open(src_path, encoding="utf-8") as f:
        bundle = json.load(f)["clients"]
    paths = {}
    for name in clients:
        data = bundle[name]
        groups = {key: data["gaps"][key] for key in ("I6", "S3", "S4", "S5", "S13") if key in data["gaps"]}
        snapshot = {"clients": {name: {"build": data["build"], "gaps": groups}}}
        path = os.path.join(directory, name + ".json")
        with open(path, "w", encoding="utf-8") as f:
            f.write(json.dumps(snapshot, separators=(",", ":"), allow_nan=False))
        paths[name] = path
    return paths


def prepare_surfaces(directory, clients):
    try:
        r = run_luajit(["tests/surface_data.lua", directory, *clients], ROOT, TEST_TIMEOUT)
    except subprocess.TimeoutExpired as e:
        raise ValueError("client preparation timed out") from e
    if r.returncode == 77:  # LuaJIT without string.buffer uses the original JSON path.
        return None
    if r.returncode:
        raise ValueError("client preparation failed: " + (r.stderr or r.stdout).strip())
    return directory


def absence_rules(required):
    """Only the bundled surfaces and the active TOC can identify a missing provider."""
    if not isinstance(required, dict):
        return {}
    rules = {cl: {key: case["expectedAbsent"] for key, case in cases.items()
                  if isinstance(case, dict) and "expectedAbsent" in case} for cl, cases in required.items()}
    if not any(rules.values()):
        return {}
    builds, names, members = {}, {}, {}
    for cl in CLIENT_ALIAS:
        with open(os.path.join(ROOT, "tools", "clients", cl + ".json"), encoding="utf-8") as f:
            data = json.load(f)
        builds[cl] = data["build"]
        names[cl] = set().union(*(data[key] for key in
                                  ("functions", "namespaces", "tables", "frames", "values", "strings", "fields", "keyed")))
        members[cl] = {name for key, group in data["namespaces"].items() if key.startswith("C_") for name in group}
    # Reviewed provider exports and legacy probe, documented in docs/contracts.md (#1020).
    aliases = {"EUI_Bags": "EllesmereUIBags", "DFLProfessionJournalNS": "DFLProfessionJournal"}
    with open(os.path.join(ROOT, "tools", "clients", "absent-names.json"), encoding="utf-8") as f:
        absent = json.load(f)["clients"]   # make ui-source checks it against Blizzard's code

    def never(cl, name):
        """The client has the name only inside a C_ namespace, never loads the window, or numbers no tab of the window that high (#1200)."""
        known, other = absent[cl], absent["forever" if cl == "era" else "era"]
        if known["build"] != builds[cl] or name in known["loadable"]:
            return False
        tab = re.fullmatch(r"(\w+?)Tab([1-9][0-9]*)", name)
        return (name in members[cl] or name in known["notLoaded"]
                or tab is not None and (tab[1] in known["notLoaded"] and tab[1] in other["tabs"]
                                        or int(tab[2]) > known["tabs"].get(tab[1], math.inf)))
    legacy = {("forever", build, "ContainerFrame_UpdateItems") for build in ("1.60.1.71427", "1.60.1.71542", "1.60.1.71619")}
    def rule(cl, name, claim):
        claim = claim if isinstance(claim, dict) else {"check": claim}
        row = dict(check=claim["check"], build=builds[cl], client=cl)
        if name in names[cl] or "provider" in claim and name in absent[cl]["loadable"]:
            row["present"] = True
        elif "provider" in claim:
            row.update(provider=claim["provider"], source=claim["source"])
        elif never(cl, name):
            pass
        elif not any(name in group for group in names.values()) and (cl, builds[cl], name) not in legacy:
            row["provider"] = aliases.get(name, name)
        else:
            return row   # only the other client's inventory has the name: Blizzard's code can still build it here from pieces
        row["settles"] = not row.get("present", False)
        return row
    return {cl: {key: {n: rule(cl, n, label) for n, label in probes.items()}
                 for key, probes in cases.items()} for cl, cases in rules.items() if cases}


KEPT = None  # ct check puts a list here: (folder, result) of each whole test run, so that its report needs no run of its own

def default_level():
    """The offline level of a test that names none. The runner also knows a newer one (Runner.LEVEL), which a test or CT_TEST_LEVEL asks for."""
    with open(os.path.join(ROOT, "tools", "entry_runner.lua"), encoding="utf-8") as f:
        return int(re.search(r"^Runner\.DEFAULT = (\d+)$", f.read(), re.M).group(1))

def addon_tests(folder, client=None, name=None, recordings=None, tests=None, jobs=None, fail_fast=False, fail_on_error=False, optional_deps=True, check_scenarios=False, force_errors=False, static_snapshot=None, require_ui_source=(), track_measurements=False, exact_name=False, pin_ui_source=False, ui_helpers=(), gap_trace=None, checkpoints=None, surfaces=None, visual=None, level=None, timing=False):
    """Run ct test for an addon folder: every test_*.lua and *_test.lua in tests/ (or in tests, a folder anywhere) that calls ct.test, once for each client the folder has a TOC for, each file and client in
    its own luajit process (tools/addon_test.lua), from the addon's folder. Returns {"results": [{client, file, name, ok, detail}],
    "outputs": {(client, file): what the file wrote}, "nilReads": {client: (interface, names)}, "skipped": [files], "builds": {client: build},
    "handledErrors": {client: [{message, stack}]}}. Verification can require errors to fail even when a test opts out.
    Raises ValueError for a folder that cannot be tested."""
    if not os.path.exists(os.path.join(ROOT, "tools", "addon_test.lua")):
        raise ValueError("test needs tools/addon_test.lua (missing): reinstall the tools")
    if jobs is not None and (not isinstance(jobs, int) or jobs < 1):
        raise ValueError("--jobs must be a whole number from 1")
    limit = test_timeout()
    shared = None
    if not level and os.environ.get("CT_TEST_LEVEL"):   # for the tests that name no level
        level = os.environ["CT_TEST_LEVEL"]
        if not re.fullmatch("[7-9]|[1-9][0-9]", level):
            raise ValueError("CT_TEST_LEVEL must be an offline level from 7, such as 9 (it is %s)" % level)
        if int(level) != default_level():
            shared = int(level)
            print("note: CT_TEST_LEVEL=%d: tests that name no level run at offline level %d, not %d" % (shared, shared, default_level()), file=sys.stderr)
    folder = os.path.realpath(folder)
    if not os.path.isdir(folder):
        raise ValueError("%s is not a folder" % folder)
    tocs = addon_tocs(folder)
    if not tocs:
        raise ValueError("%s has no .toc file with an ## Interface: line for Era (10000-15999) or Forever (16000-19999): run ct test in the addon's folder, or name it" % folder)
    if client:
        if client not in tocs:
            raise ValueError("%s has no TOC for %s (its TOCs are for %s)" % (folder, client, ", ".join(sorted(tocs))))
        tocs = {client: tocs[client]}
    pins = {}
    if pin_ui_source:
        import ui_source
        pins = ui_source.verified_pins(tocs)
    if tests:   # a repo that keeps its tests outside the folder it ships
        tests_dir = os.path.realpath(tests)
        if not os.path.isdir(tests_dir):
            raise ValueError("%s is not a folder" % tests)
    else:
        tests_dir = os.path.join(folder, "tests")
    # test_x.lua or x_test.lua. A file that never names ct.test belongs to another runner (such as the addon's own harness): it is skipped.
    pat = glob.escape(tests_dir)
    named = sorted(p for p in set(glob.glob(os.path.join(pat, "test_*.lua")) + glob.glob(os.path.join(pat, "*_test.lua"))) if os.path.isfile(p))
    files, skipped, size = [], [], {}
    for path in named:
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                size[path] = len(CT_TEST_NAMED.findall(f.read()))
            (files if size[path] else skipped).append(path)
        except OSError as e:
            raise ValueError("cannot read %s: %s" % (path, e))
    if not files:
        where = tests_dir if tests else os.path.join(folder, "tests")
        if skipped:
            raise ValueError("%s has %d test file(s), and none calls ct.test: they are for another runner. Put ct tests in their own files (docs/addon-tests.md)%s" % (where, len(skipped), "" if tests else ", or run ct init " + shlex.quote(folder)))
        raise ValueError("%s has no test_*.lua or *_test.lua: write one (docs/addon-tests.md)%s" % (where, "" if tests else ", or run ct init " + shlex.quote(folder)))
    if recordings:
        recordings = os.path.realpath(recordings)
    def shown(p):   # inside the addon folder: from it; elsewhere: from the current folder, or whole when that is another drive
        try:
            return os.path.relpath(p, folder if p.startswith(folder + os.sep) else os.getcwd())
        except ValueError:
            return p
    clients = [cl for cl in CLIENT_ALIAS if cl in tocs]
    # Level 10 always runs Blizzard's own UI code. Tests that name level 9 or lower need none, so a run without the code stops only when one needs it.
    pinned, unpinned, pinned_lock = {}, {}, threading.Lock()
    def pinned_source(cl, need):   # need: the level, for the message
        import ui_source
        with pinned_lock:   # check cache without holding lock across subprocess git checks
            if cl in pinned:
                return pinned[cl]
            if (cl, need) in unpinned:
                raise ValueError(unpinned[cl, need])
        try:
            res = ui_source.ready([cl], need)[cl]
        except ValueError as e:
            with pinned_lock:
                unpinned[cl, need] = str(e)
            raise
        with pinned_lock:
            pinned[cl] = res
            return res
    eff_level = int(level or default_level())
    if eff_level >= 10:
        if len(clients) > 1:
            # Verify both pinned UI sources concurrently before spawning the zygotes.
            from concurrent.futures import ThreadPoolExecutor
            with ThreadPoolExecutor(max_workers=len(clients)) as pool:
                futs = [pool.submit(pinned_source, cl, eff_level) for cl in clients]
                for fut in futs:
                    with contextlib.suppress(ValueError):
                        fut.result()
        else:
            for cl in clients:
                with contextlib.suppress(ValueError):
                    pinned_source(cl, eff_level)
    tasks = [(cl, path) for cl in clients for path in files]
    workers = 1 if fail_fast else test_workers(jobs, tasks, clients)
    rules = absence_rules(check_scenarios)
    use_zygote = (
        os.name != "nt"
        and os.environ.get("CT_FORK") not in ("0", "1")
        and os.environ.get("CT_ZYGOTE") != "0"
        and not fail_fast
        and not visual
        and gap_trace is None
        and run_luajit is _ORIG_RUN_LUAJIT
        and eff_level >= 9
        and os.path.exists(os.path.join(ROOT, "tools", "ct_zygote.lua"))
    )
    cache_dir = None if os.environ.get("CT_CACHE") == "0" else (os.environ.get("CT_CACHE_DIR") or os.path.join(slots.cache(), "bin-v1"))
    if cache_dir and not os.environ.get("CT_CACHE_DIR"):   # never in a folder that the user chose
        prune_cache(cache_dir)
    cache_env = dict(os.environ, CT_CACHE_DIR=cache_dir) if cache_dir else None
    stamps_cache, stamps_lock = {}, threading.Lock()

    def client_cache_stamps(cl):
        if not cache_dir:
            return None
        with stamps_lock:
            if cl in stamps_cache:
                return stamps_cache[cl]
        ui_src = pinned.get(cl) if eff_level >= 10 else (os.path.realpath(os.environ["CT_UI_SOURCE_" + cl.upper()]) if cl in pins else None)
        st = _bin_cache_stamps(cl, ui_src)
        with stamps_lock:
            stamps_cache[cl] = st
        return st

    results, outputs, nil_reads, left, empty, warned, builds, handled = [], {}, {}, 0, {}, {}, {}, {}
    with tempfile.TemporaryDirectory() as d:
        # For short runs or the zygote (which loads each client surface once), skip pre-pass validation.
        if not use_zygote and not surfaces and len(tasks) > 8 * workers:
            surfaces = prepare_surfaces(d, tocs)
        snapshots = {}
        if not static_snapshot:
            try:
                snapshots = addon_snapshots(d, tocs, cache_dir=cache_dir)
            except (OSError, KeyError, TypeError, ValueError):
                # Let the harness read a missing, partial or malformed bundle as before.
                pass

        def build_payload(idx, cl, path):
            out = os.path.join(d, "result_%d.json" % idx)
            t = tocs[cl]
            payload = {k: v for k, v in {"toc": t["toc"], "client": cl, "interface": t["interface"], "addon": t["addon"], "file": path, "out": out,
                                         "testDir": tests_dir, "level": level and int(level), "name": name, "exactName": exact_name, "recordings": recordings, "failOnError": fail_on_error,
                                         "forceErrors": force_errors, "trackMeasurements": track_measurements, "checkScenarios": bool(check_scenarios), "timing": timing, "limit": limit}.items() if v}
            if visual:
                payload["visual"] = visual.job(idx, cl, path, d)
            if surfaces:
                payload["surfaces"] = surfaces
            if gap_trace is not None:
                payload["gapTrace"] = gap_trace[cl]
            if checkpoints and cl in checkpoints:
                payload["checkpoints"] = checkpoints[cl]
            if cl in pins:
                payload["uiHelpers"] = ui_helpers
                payload["uiSource"] = os.path.realpath(os.environ["CT_UI_SOURCE_" + cl.upper()])
            if cl in pinned:
                payload["pinnedSource"] = pinned[cl]
            if static_snapshot:
                payload["staticSnapshot"] = static_snapshot
            elif cl in snapshots:
                payload["bundledSnapshot"] = snapshots[cl]
            if isinstance(check_scenarios, dict):
                if cl in require_ui_source:
                    payload["sourceScenarios"] = dict.fromkeys(check_scenarios.get(cl, {}), True)
                payload["eventSequences"] = {key: case["eventSequence"] for key, case in check_scenarios.get(cl, {}).items()
                                             if isinstance(case, dict) and "eventSequence" in case}
                if cl in rules:
                    payload["absenceRules"] = rules[cl]
            if optional_deps is False:
                payload["optionalDeps"] = False
            if cache_dir:
                st = client_cache_stamps(cl)
                if st:
                    payload["cacheStamps"] = st
            return payload, out

        def run_one(idx, cl, path, spent=0):
            job = os.path.join(d, "job_%d.json" % idx)
            payload, out = build_payload(idx, cl, path)
            with open(job, "w", encoding="utf-8") as f:
                json.dump(payload, f)
            try:
                command = [os.path.join(ROOT, "tools", "addon_test.lua"), job]
                began = time.monotonic()
                if visual and visual.live:
                    r = visual.run(command, folder, payload["visual"], limit)
                elif run_luajit is _ORIG_RUN_LUAJIT and cache_env is not None:
                    r = run_luajit(command, folder, limit, env=cache_env, progress=out + ".progress")
                else:
                    r = run_luajit(command, folder, limit, progress=out + ".progress")
                printed = (r.stdout or "") + (r.stderr or "")
                spent += getattr(r, "seconds", time.monotonic() - began)   # a live run waits for no slot
            except subprocess.TimeoutExpired as e:
                spent += time.monotonic() - began
                r, printed = None, e.stdout.decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
            try:
                with open(out, encoding="utf-8") as f:
                    res = json.load(f)
            except (OSError, ValueError):
                why = "the runner wrote no result"
                if r is None:
                    why = "ran longer than %d seconds, so it was stopped" % limit
                    with contextlib.suppress(OSError, IndexError), open(out + ".progress", encoding="utf-8", errors="replace") as f:
                        why += " in the test \"%s\"" % f.read().splitlines()[-1][1:]
                res = {"error": why, "tests": []}
            if res.get("needsUiSource") and "pinnedSource" not in payload:
                pinned_source(cl, res["needsUiSource"])   # raises with the setup command when there is none
                os.remove(out)      # a restart that writes nothing must not leave the first answer
                return run_one(idx, cl, path, spent)
            if visual:
                visual.collect(idx, payload["visual"])
            if timing:
                times.append({"client": cl, "file": shown(path), "seconds": spent, **(res.get("timing") or {})})
            return cl, path, res, printed

        times = []
        completed = []
        if use_zygote:
            import signal
            from concurrent.futures import ThreadPoolExecutor
            if jobs is not None:
                total_w = jobs
            else:
                try:
                    avail_cpus = len(os.sched_getaffinity(0))
                except (AttributeError, OSError):
                    avail_cpus = os.cpu_count() or 1
                total_w = max(len(clients), min(avail_cpus, 8))

            def client_budget(cl):
                if len(clients) == 1:
                    return max(1, total_w)
                if jobs is not None:
                    fw = max(1, (total_w * 2) // 3) if total_w >= 3 else 1
                    return fw if cl == "forever" else max(1, total_w - fw)
                fw = max(1, min(total_w, (total_w * 3) // 4))
                ew = max(1, min(3, total_w - fw + 1)) if (total_w >= 6 and len(files) <= 4) else max(1, total_w - fw)
                return fw if cl == "forever" else ew

            def run_zygote_client(cl, client_tasks, held):
                manifest_path = os.path.join(d, "zygote_%s.json" % cl)
                boot_out = os.path.join(d, "zygote_%s.boot" % cl)
                job_list = []
                meta_list = []
                for idx, path in client_tasks:
                    payload, out = build_payload(idx, cl, path)
                    print_out = os.path.join(d, "print_%d.txt" % idx)
                    elapsed_out = os.path.join(d, "elapsed_%d.txt" % idx)
                    payload["printOut"] = print_out
                    payload["elapsedOut"] = elapsed_out
                    job_list.append(payload)
                    meta_list.append((idx, path, payload, out, print_out, elapsed_out))
                t = tocs[cl]
                ui_src = pinned.get(cl) if eff_level >= 10 else (os.path.realpath(os.environ["CT_UI_SOURCE_" + cl.upper()]) if cl in pins else None)
                st = client_cache_stamps(cl)
                init_cfg = {k: v for k, v in {
                    "root": ROOT,
                    "client": cl,
                    "toc": t["toc"],
                    "interface": t["interface"],
                    "addon": t["addon"],
                    "level": eff_level,
                    "recordings": recordings,
                    "surfaces": surfaces,
                    "staticSnapshot": static_snapshot,
                    "bundledSnapshot": snapshots.get(cl) if not static_snapshot else None,
                    "cacheStamps": st,
                }.items() if v is not None}
                if ui_src:
                    init_cfg["uiSource"] = ui_src
                elif eff_level >= 10:
                    init_cfg["uiSource"] = False
                # Only boot a shared client in the zygote if pinned UI source is available when needed (level >= 10).
                manifest = {
                    "client": cl,
                    "jobs": job_list,
                    "maxWorkers": client_budget(cl),
                    "timeout": limit,
                    "workDir": d,
                    "bootOut": boot_out,
                }
                if eff_level < 10 or ui_src:
                    manifest["init"] = init_cfg
                with open(manifest_path, "w", encoding="utf-8") as f:
                    json.dump(manifest, f)
                cmd = ["luajit", os.path.join(ROOT, "tools", "ct_zygote.lua"), manifest_path]
                proc = None
                z_stderr = ""
                env = dict(cache_env if cache_env is not None else os.environ)
                if held:
                    env.update(held)
                try:
                    proc = subprocess.Popen(cmd, cwd=folder, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env, start_new_session=True)
                    quiet = limit + 60   # it stops each test at the limit, and each test makes files in d when it starts and ends
                    while True:
                        try:
                            _, z_stderr = proc.communicate(timeout=quiet)
                            break
                        except subprocess.TimeoutExpired:
                            if time.time() - os.stat(d).st_mtime > quiet:
                                raise ValueError("the test runner for %s hangs: no test started or ended for %d seconds. CT_ZYGOTE=0 runs the tests without it" % (cl, quiet)) from None
                except FileNotFoundError:
                    raise ValueError("this command needs luajit, which is not installed. Install it with: %s (ct doctor checks the tools)" % luajit_hint())
                except BaseException:
                    if proc is not None and proc.poll() is None:
                        with contextlib.suppress(OSError):
                            os.killpg(proc.pid, signal.SIGKILL)
                        with contextlib.suppress(Exception):
                            proc.wait(timeout=5)
                    raise
                finally:
                    if proc is not None:   # a process that a test started and that outlived its test
                        with contextlib.suppress(OSError):
                            os.killpg(proc.pid, signal.SIGKILL)
                out_map = {}
                for idx, path, payload, out, print_out, elapsed_out in meta_list:
                    printed = ""
                    if os.path.exists(print_out):
                        with open(print_out, encoding="utf-8", errors="replace") as pf:
                            printed = pf.read()
                    spent = 0.0
                    if os.path.exists(elapsed_out):
                        with contextlib.suppress(OSError, ValueError):
                            with open(elapsed_out, encoding="utf-8") as ef:
                                spent = float(ef.read().strip())
                    try:
                        with open(out, encoding="utf-8") as rf:
                            res = json.load(rf)
                    except (OSError, ValueError):
                        why = z_stderr.strip() or "the runner wrote no result"
                        res = {"error": why, "tests": []}
                    if res.get("alone") or res.get("needsUiSource") and "pinnedSource" not in payload:
                        if not res.get("alone"):
                            pinned_source(cl, res["needsUiSource"])
                        with contextlib.suppress(OSError):
                            os.remove(out)
                        out_map[(cl, path)] = spent   # run_one goes on from here when the slot is free
                    else:
                        if timing:
                            times.append({"client": cl, "file": shown(path), "seconds": spent, **(res.get("timing") or {})})
                        out_map[(cl, path)] = (cl, path, res, printed)
                return out_map

            by_client = {cl: [] for cl in clients}
            for idx, (cl, path) in enumerate(tasks):
                by_client[cl].append((idx, path))
            results_map = {}
            # One slot covers the Era + Forever zygote pair (jointly budgeted to total_w and under 1 GB combined) so a single ct test run never self-serializes.
            with slots.slot("addon_test.lua") as held:
                if len(clients) > 1:
                    ex = ThreadPoolExecutor(max_workers=min(len(clients), total_w))   # -j 1 runs one client after the other
                    try:
                        futs = {cl: ex.submit(run_zygote_client, cl, by_client[cl], held) for cl in clients}
                        for cl in clients:
                            results_map.update(futs[cl].result())
                    finally:
                        ex.shutdown(wait=True, cancel_futures=True)
                else:
                    cl = clients[0]
                    results_map.update(run_zygote_client(cl, by_client[cl], held))
            with ThreadPoolExecutor(max_workers=max(1, min(total_w, len(tasks)))) as ex:
                alone = {task: ex.submit(run_one, idx, *task, results_map[task]) for idx, task in enumerate(tasks) if not isinstance(results_map[task], tuple)}
            for task in tasks:
                completed.append(alone[task].result() if task in alone else results_map[task])
        elif workers > 1 and not fail_fast:
            from concurrent.futures import ThreadPoolExecutor
            from itertools import product
            ex = ThreadPoolExecutor(max_workers=workers)
            try:
                # Dispatch each file across clients first, then restore client-major report order. The file with the most tests starts
                # first, so that a long one does not run alone at the end (#1265). The number of a job stays the one of the path order.
                order = sorted(enumerate(product(files, clients)), key=lambda job: -size[job[1][0]])
                futs = {(cl, path): ex.submit(run_one, i, cl, path) for i, (path, cl) in order}
                for task in tasks:
                    completed.append(futs[task].result())
            finally:
                # Also after Ctrl+C: a job that still runs writes to the folder that is removed next (#1281).
                ex.shutdown(wait=True, cancel_futures=True)
        else:
            for idx, (cl, path) in enumerate(tasks):
                item = run_one(idx, cl, path)
                completed.append(item)
                res = item[2]
                if fail_fast and (res.get("error") or any(not t.get("ok") for t in res.get("tests") or [])):
                    break

        providers, without_code, not_loaded, needs = {}, set(), {}, collections.defaultdict(set)
        skipped_scenarios, filtered_scenarios = set(), set()
        names_by_client, iface_by_client, seen_handled, guessed_by_client = {}, {}, {}, {}
        chosen, windows, touched = collections.defaultdict(set), collections.defaultdict(set), {cl: set() for cl in tocs}
        unexplained = collections.defaultdict(set)
        expected, unresolved = collections.defaultdict(set), collections.defaultdict(set)
        measured = {cl: {} for cl in tocs}
        mocks = {cl: {} for cl in tocs}
        traces = {cl: [] for cl in tocs} if gap_trace is not None else {}
        for cl, path, res, printed in completed:
            if gap_trace is not None:
                if res.get("gapTrace") != {} and not isinstance(res.get("gapTrace"), list):
                    raise ValueError("level 9 gap trace unavailable")
                traces[cl].extend(as_list(res["gapTrace"]))
            rel = shown(path)
            if printed.strip():
                outputs[(cl, rel)] = printed
            if res.get("error"):
                results.append({"client": cl, "file": rel, "name": None, "ok": False, "detail": res["error"]})
            for t in res.get("tests") or []:
                row = {"client": cl, "file": rel, "name": t["name"], "ok": bool(t.get("ok")), "detail": t.get("detail") or ""}
                if t.get("predicts"):
                    row["predicts"] = list(t["predicts"])
                if t.get("scenario"):
                    row["scenario"] = t["scenario"]
                    if check_scenarios:
                        row["checks"] = list(t.get("checks") or [])
                        if t.get("expectedAbsent"):
                            row["expectedAbsent"] = t["expectedAbsent"]
                        if t.get("fidelity"):
                            unresolved[cl].update(t["fidelity"].get("unverifiedAbsences", []))
                        if checkpoints and t.get("observed"):
                            row["observed"] = t["observed"]
                        if t.get("fidelity"):
                            row["fidelity"] = {k: sorted(v) if isinstance(v, list) else v
                                               for k, v in t["fidelity"].items()}
                        if t.get("failedCheck"):
                            row["failedCheck"] = t["failedCheck"]
                        if "matchedEvents" in t:
                            row["matchedEvents"] = list(t["matchedEvents"] or [])
                if t.get("interactions"):
                    row["interactions"] = int(t["interactions"])
                results.append(row)
            if res.get("chosenDefaults"):
                chosen[cl].update(res["chosenDefaults"])
            windows[cl].update(res.get("windowAnswers") or ())
            touched[cl].update(res.get("touched") or ())
            if res.get("guessedKeys"):
                guessed_by_client.setdefault(cl, set()).update(res["guessedKeys"])
            skipped_scenarios.update((cl, sid) for sid in res.get("skippedScenarios") or [])
            filtered_scenarios.update((cl, sid) for sid in res.get("filteredScenarios") or [])
            left += res.get("leftOut") or 0
            names = res.get("nilReads") or []
            names_by_client.setdefault(cl, set()).update(names)
            for api, counts in (res.get("mockAnswers") or {}).items():
                mocks[cl].setdefault(api, collections.Counter()).update(counts)
            for api, counts in (res.get("measuredCalls") or {}).items():
                measured[cl].setdefault(api, collections.Counter()).update(counts)
            fresh = res.get("freshSavedReads") or {}
            explained = res.get("expectedAbsent") or {}
            expected[cl].update(n for n in names if explained.get(n) is True)
            unexplained[cl].update(n for n in names if fresh.get(n) is not True and explained.get(n) is not True)
            empty[cl] = merge_empty_calls(empty.get(cl, []), as_list(res.get("emptyCalls")))
            needs[cl].update(res.get("needsLevel10") or ())
            if res.get("withoutUiSource"):
                without_code.add(cl)
            not_loaded.setdefault(cl, set()).update(as_list(res.get("uiSourceNotLoaded")))
            if "uiSourceProviders" in res:
                count = res["uiSourceProviders"]
                providers[cl] = min(providers.get(cl, count), count)
            warned.setdefault(cl, [])
            warned[cl] += [w for w in as_list(res.get("warnings")) if w not in warned[cl]]
            handled.setdefault(cl, [])
            seen_handled.setdefault(cl, {})
            for e in as_list(res.get("handledErrors")):
                hk = (e.get("message", ""), e.get("stack", ""))
                if hk not in seen_handled[cl]:
                    entry = dict(e)
                    seen_handled[cl][hk] = entry
                    handled[cl].append(entry)
                elif e.get("failedTest"):
                    seen_handled[cl][hk]["failedTest"] = True
            if res.get("interface") and cl not in iface_by_client:
                iface_by_client[cl] = res["interface"]
            if res.get("build") and cl not in builds:
                builds[cl] = res["build"]
        for cl in clients:
            if cl in iface_by_client:
                nil_reads[cl] = (iface_by_client[cl], names_by_client.get(cl, set()))
            if cl in warned:
                warned[cl].extend(restriction_warnings(chosen.get(cl, ()), (e["name"] for e in empty[cl])))
    for cl in sorted({cl for cl, _, res, _ in completed if res.get("pinnedCode")} & pinned.keys()):
        import ui_source
        ui_source.unchanged(cl, pinned[cl])
        pins = {**pins, cl: ui_source.PINS[cl][1]}
    explain_missing_libraries(folder, results)
    got = {"results": results, "outputs": outputs, "nilReads": nil_reads, "skipped": [shown(p) for p in skipped], "leftOut": left, "skippedScenarios": skipped_scenarios, "filteredScenarios": filtered_scenarios, "clients": clients,
            **({"gapTrace": traces} if gap_trace is not None else {}), **({"timing": times} if timing else {}),
            "measuredCalls": measured, "mockAnswers": mocks, "touched": {cl: sorted(v) for cl, v in touched.items()},
            "freshSavedReads": {cl: sorted(names - unexplained[cl] - expected[cl]) for cl, names in names_by_client.items()},
            "expectedAbsent": {cl: sorted(group - unexplained[cl]) for cl, group in expected.items() if group},
            "unverifiedAbsences": {cl: sorted(group) for cl, group in unresolved.items() if group},
            "emptyCalls": empty, "warnings": warned, "uiSourceProviders": providers, "withoutUiSource": sorted(without_code & providers.keys()), "uiSourceNotLoaded": {cl: sorted(v) for cl, v in not_loaded.items() if v}, "needsLevel10": {cl: sorted(names) for cl, names in needs.items() if names}, "uiSourcePins": pins, "builds": builds, "handledErrors": handled, "sharedLevel": shared,
            "chosenDefaults": {cl: sorted(v) for cl, v in chosen.items()},
            "windowAnswers": {cl: names for cl, v in windows.items() if (names := window_names(v, chosen[cl]))},
            "guessedKeys": {cl: sorted(v) for cl, v in guessed_by_client.items()}}
    if KEPT is not None and not name:
        KEPT.append((folder, got))
    return got


def timing_lines(rows):
    """ct test --timing: where the time went, slowest file first. Counts and file names only."""
    def count(n, what):
        return "%d %s%s" % (n, what, "" if n == 1 else "s")
    lines = ["Time in test files: %.1f s (added up over the workers, without the wait for a free slot)" % sum(r["seconds"] for r in rows)]
    for r in sorted(rows, key=lambda r: (-r["seconds"], r["client"], r["file"])):
        line = "%8.1f s  %-8s %s" % (r["seconds"], r["client"], r["file"])
        if "loads" in r:
            line += ": " + ", ".join((count(r["loads"], "client load"), count(r["reloads"], "reload"), count(r["frames"], "frame step")))
        lines.append(line)
        if r.get("fresh"):
            lines.append("%12sloaded the addon for each test, because %s" % ("", r["fresh"]))
        if r.get("kept") or r.get("stale") or r.get("discarded"):
            why = ", ".join("%s: %d" % x for x in sorted(dict(r.get("reasons") or {}).items()))
            lines.append("%12s%s, %d discarded%s" % ("", count(r["kept"], "shared result") + " used", r["discarded"], " (%s)" % why if why else "")
                         + (", %d thrown away later (another test changed the state)" % r["stale"] if r.get("stale") else ""))
    return lines

def known_scenario_event(item, known):
    if isinstance(item, dict):
        if set(item) != {"event", "source"} or item["source"] not in ("simulator", "injected"):
            return False
        item = item["event"]
    return isinstance(item, str) and item in known


def scenario_requirements(path):
    def unique(pairs):
        obj = dict(pairs)
        if len(obj) != len(pairs):
            raise ValueError("duplicate client or scenario in " + path)
        return obj

    with open(path, encoding="utf-8") as f:
        required = json.load(f, object_pairs_hook=unique)
    if not isinstance(required, dict) or not required or set(required) - {"era", "forever"}:
        raise ValueError("scenario file must map era or forever to scenarios")
    for client, cases in required.items():
        if not isinstance(cases, dict) or not cases:
            raise ValueError(client + " needs at least one scenario")
        known = None
        for name, labels in cases.items():
            if isinstance(labels, dict) and "expectedAbsent" in labels:
                missing = labels["expectedAbsent"]
                def valid(claim):
                    if isinstance(claim, dict):   # the global of an optional addon with another name than its folder (#1201)
                        if set(claim) != {"check", "provider", "source"} or not all(isinstance(v, str) and v.strip() for v in claim.values()):
                            return False
                        claim["source"] = os.path.join(os.path.dirname(os.path.abspath(path)), claim["source"])
                        if not os.path.isfile(claim["source"]):
                            raise ValueError(f"{client} scenario {name!r}: the source of an expectedAbsent claim is not a file: {claim['source']}")
                        claim = claim["check"]
                    return isinstance(claim, str) and claim in labels["checks"]
                if (not isinstance(missing, dict) or not missing or not isinstance(labels.get("checks"), list)
                        or any(not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", key) or not valid(claim)
                               for key, claim in missing.items())):
                    raise ValueError(f"{client} scenario {name!r} needs expectedAbsent to map globals to required checks")
                if set(labels) == {"checks", "expectedAbsent"}:
                    labels = labels["checks"]
            if isinstance(labels, dict):
                if known is None:
                    with open(os.path.join(ROOT, "tools", "events", client + ".json"), encoding="utf-8") as events:
                        known = json.load(events)["events"]
                seq = labels.get("eventSequence")
                if (set(labels) - {"expectedAbsent"} != {"checks", "eventSequence"} or not isinstance(seq, list) or not seq
                        or not all(known_scenario_event(ev, known) for ev in seq)):
                    raise ValueError("%s scenario %r needs checks and a nonempty eventSequence of known events (optional source simulator or injected)" % (client, name))
                labels = labels["checks"]
            if (not name.strip() or not isinstance(labels, list) or not labels
                    or not all(isinstance(x, str) and x.strip() for x in labels) or len(set(labels)) != len(labels)):
                raise ValueError("%s scenario %r needs a name and a nonempty list of unique check labels" % (client, name))
    return required


def scenario_report(got, required):
    tests = collections.defaultdict(list)
    for result in got["results"]:
        if result.get("scenario"):
            tests[result["client"], result["scenario"]].append(result)
    rows = []
    for client, cases in required.items():
        for name, case in cases.items():
            labels, sequence = (case["checks"], case.get("eventSequence", [])) if isinstance(case, dict) else (case, [])
            matches = tests[client, name]
            matched = []
            missing = labels
            if not matches:
                status = "skipped" if (client, name) in got["skippedScenarios"] else "missing"
            elif len(matches) > 1 or (client, name) in got.get("filteredScenarios", ()):
                status = "duplicate"
            else:
                test = matches[0]
                missing = [label for label in labels if label not in test.get("checks", [])]
                matched = test.get("matchedEvents", [])
                status = "failed" if not test["ok"] else "unverified" if missing or matched != sequence else "verified"
            rows.append({"client": client, "scenario": name, "status": status, "missingChecks": missing})
            if status in ("verified", "unverified", "failed") and test.get("fidelity"):
                rows[-1]["fidelity"] = test["fidelity"]
            if status == "verified" and test.get("expectedAbsent"):
                rows[-1]["expectedAbsent"] = test["expectedAbsent"]
            if status == "failed" and test.get("failedCheck") in labels:
                rows[-1]["failedCheck"] = test["failedCheck"]
            if sequence:
                rows[-1].update(matchedEvents=matched, missingEvents=sequence[len(matched):])
    return rows


CONFIDENCE_RANK = {"UNTESTED": 0, "LOW": 1, "LOAD_ONLY": 2, "PARTIAL": 3, "HIGH": 4}

def restriction_warnings(*groups):
    calls = set().union(*groups)
    if "table.freeze" in calls:
        yield ("table.freeze guards direct writes in Lua files of TOCs mentioning freeze. XML, dynamic scripts, "
               "function declarations, other TOCs and cross-addon ownership can escape these checks.")
    for api in ("SetTableSecurityOption", "settablesecurity"):
        if api in calls:
            yield (api + " checks raw writes and retained secret keys offline. The checks can miss raw reads, "
                   "existing keys and transient access. Live enforcement is unverified.")
    if "setsecurehookforbidden" in calls:
        yield "setsecurehookforbidden is unsupported. Only documented static hook bans are enforced. No dynamic ban is applied."


# Each type of claim: its label, and the best level that an offline test can give it (docs/coverage.md, #1084).
CLAIM_TYPES = {
    "logic": ("logic and saved data", "HIGH"),
    "layout": ("layout and click areas", "HIGH"),
    "drawing": ("drawing", "PARTIAL"),
    "events": ("event order and timing", "PARTIAL"),
    "server": ("server answers", "PARTIAL"),
}

def assumption_lines(chosen):
    """What a reader must know about the assumed answers of a run: the replies that follow server rules, and those that Blizzard's code asked for."""
    texts = (("serverRules.", "these replies follow server rules from documents and emulators, not a reading of the game: "),
             ("blizzard.", "Blizzard's own code asked for these assumed answers: "))
    found = [(text, [n[len(prefix):] for n in chosen if n.startswith(prefix)]) for prefix, text in texts]
    return [text + ", ".join(names) for text, names in found if names]

def window_names(windows, chosen):
    """The windowAnswers without those that already count under their own name or as blizzard.<name>, and each name once: blizzard.<name> before login.<name>."""
    chosen, found = set(chosen), {}
    for n in sorted(windows):
        found.setdefault(n.split(".", 1)[1] if n.startswith(("login.", "blizzard.")) else n, n)
    return sorted(n for name, n in found.items() if not {n, name, "blizzard." + name} & chosen)

def window_lines(names):
    """The assumed replies that only Blizzard's own window asked for, while the addon and the test used none of the data (#1202), and the assumed
    answers that Blizzard's windows took during the login (#1186)."""
    login = [n[6:] for n in names or [] if n.startswith("login.")]
    replies = [n.split(".", 1)[-1] for n in names or [] if not n.startswith("login.")]
    lines = ["only Blizzard's own window asked for these assumed replies. They do not lower the score. Do not rely on what that window shows: "
             + ", ".join(replies)] if replies else []
    if login:
        lines.append(f"Blizzard's windows took {len(login)} assumed answers during the login. They do not lower the score. Before you check a "
                     "window that shows one, set it with the clientState option of the test: " + ", ".join(login))
    return lines

def claim_levels(level, touched, mocks, chosen=()):
    """The level of each type of claim. A type that no test touched is NOT_CHECKED."""
    seen = {"logic", *touched, *(["server"] if mocks or any(n.startswith("serverRules.") for n in chosen) else [])}
    return {kind: min(level, best, key=CONFIDENCE_RANK.get) if kind in seen and level != "UNTESTED" else "NOT_CHECKED"
            for kind, (_, best) in CLAIM_TYPES.items()}

def confidence_report(got, *, defaults_only=None):
    """Summarize behavioral confidence per client: UNTESTED (0 tests), LOW (failures/errors), PARTIAL (stubs/defaults/nil reads/guessed keys), or HIGH."""
    out = {}
    for cl in got.get("clients") or []:
        res = [r for r in got.get("results") or [] if r.get("client") == cl]
        passed = sum(1 for r in res if r.get("ok"))
        failed = sum(1 for r in res if not r.get("ok"))
        calls = (got.get("emptyCalls") or {}).get(cl, [])
        providers = got.get("uiSourceProviders", {}).get(cl)
        ui_errors = [e["name"] for e in calls if e.get("uiSourceError")]
        stubs = [e["name"] for e in calls if not e.get("defaulted") and not e.get("uiSourceError")]
        defaults = [e["name"] for e in calls if e.get("defaulted")]
        mocks = (got.get("mockAnswers") or {}).get(cl, {})
        chosen = (got.get("chosenDefaults") or {}).get(cl, [])
        guessed = list((got.get("guessedKeys") or {}).get(cl, []))
        interactions = sum(int(r.get("interactions") or 0) for r in res)
        scenarios = sorted({r["scenario"] for r in res if r.get("scenario")})
        nils_raw = (got.get("nilReads") or {}).get(cl)
        if isinstance(nils_raw, (list, tuple)) and len(nils_raw) == 2 and isinstance(nils_raw[1], (list, tuple, set)):
            nils = sorted(str(x) for x in nils_raw[1])
        else:
            nils = sorted(str(x) for x in (nils_raw or []))
        errs = list((got.get("handledErrors") or {}).get(cl, []))
        fresh = (got.get("freshSavedReads") or {}).get(cl, [])
        absent = got.get("expectedAbsent", {}).get(cl, [])
        unresolved = got.get("unverifiedAbsences", {}).get(cl, [])
        if passed + failed == 0:
            level = "UNTESTED"
        elif failed > 0 or errs or any(w.startswith("Level 9 state violation: ") for w in (got.get("warnings") or {}).get(cl, [])):
            level = "LOW"
        elif providers == 0 or ui_errors or stubs or unresolved or set(nils).difference(fresh, absent) or guessed or any(c.get("unmatched") for c in mocks.values()):
            level = "PARTIAL"
        elif defaults or chosen:
            level = "PARTIAL"
            if defaults_only is not None:
                defaults_only.add(cl)
        else:
            level = "HIGH"
        out[cl] = {
            "level": level, "passed": passed, "failed": failed,
            **({"types": claim_levels(level, got["touched"].get(cl, ()), mocks, chosen)} if "touched" in got else {}),
            "scenarios": scenarios, "interactions": interactions,
            "unmodeledStubs": stubs, "typedDefaults": defaults,
            **({"expectedAbsent": absent} if absent else {}),
            **({"unverifiedAbsences": unresolved} if unresolved else {}),
            **({"uiSourceProviders": providers} if providers is not None else {}),
            **({"withoutUiSource": True} if cl in got.get("withoutUiSource", ()) else {}),
            **({"uiSourcePin": got["uiSourcePins"][cl]} if cl in got.get("uiSourcePins", {}) else {}),
            **({"uiSourceErrors": ui_errors} if ui_errors else {}),
            **({"uiSourceNotLoaded": got["uiSourceNotLoaded"][cl]} if (got.get("uiSourceNotLoaded") or {}).get(cl) else {}),
            **({"mockAnswers": mocks} if mocks else {}),
            **({"chosenDefaults": chosen} if chosen else {}),
            **({"windowAnswers": got["windowAnswers"][cl]} if got.get("windowAnswers", {}).get(cl) else {}),
            "guessedKeys": guessed, "nilReads": nils, "freshSavedReads": fresh, "handledErrors": len(errs),
        }
    return out

def confidence_text(conf):
    lines = ["Behavioral confidence:"]
    for cl, c in sorted(conf.items()):
        sc_txt = (", %d scenarios" % len(c["scenarios"])) if c.get("scenarios") else ""
        chosen_txt = ", %d chosen defaults" % len(c["chosenDefaults"]) if c.get("chosenDefaults") else ""
        lines.append("  %s: %s (%d passed, %d failed%s, %d interactions, %d unmodeled stubs, %d typed defaults%s, %d guessed keys, %d nil reads, %d handled errors)" % (
            cl, c["level"], c["passed"], c["failed"], sc_txt, c.get("interactions", 0), len(c["unmodeledStubs"]), len(c["typedDefaults"]), chosen_txt, len(c.get("guessedKeys") or []), len(c["nilReads"]), c["handledErrors"]))
        if c.get("types"):
            lines.append("    What this result covers:")
            for kind, level in c["types"].items():
                hint = " (look in the browser preview, then in the game)" if kind == "drawing" else ""
                lines.append("      %-24s %s%s" % (CLAIM_TYPES[kind][0] + ":", level.lower().replace("_", " ") if level == "NOT_CHECKED" else level, hint))
        if "uiSourcePin" in c:
            lines.append("    Blizzard UI commit: " + c["uiSourcePin"])
        if "uiSourceProviders" in c:
            lines.append("    Minimum Blizzard UI providers installed per load from level 9: %d" % c["uiSourceProviders"]
                         + (" (some tests ran at level 9 without Blizzard's code)" if c.get("withoutUiSource") else ""))
        if c.get("uiSourceErrors"):
            lines.append("    UI source failures: " + ", ".join(c["uiSourceErrors"]))
        if c.get("uiSourceNotLoaded"):
            lines.append("    Blizzard UI files that did not load: " + ", ".join(c["uiSourceNotLoaded"]))
        if c["unmodeledStubs"]:
            lines.append("    unmodeled stubs: " + ", ".join(c["unmodeledStubs"][:12]) + (" ..." if len(c["unmodeledStubs"]) > 12 else ""))
        if c["typedDefaults"]:
            lines.append("    typed defaults: " + ", ".join(c["typedDefaults"][:12]) + (" ..." if len(c["typedDefaults"]) > 12 else ""))
        if c.get("mockAnswers"):
            lines.append("    mocks: " + ", ".join(
                f"{api} ({counts.get('matched', 0)} matched, {counts.get('unmatched', 0)} unmatched)"
                for api, counts in sorted(c["mockAnswers"].items())))
        if c.get("chosenDefaults"):
            lines.append("    chosen defaults: " + ", ".join(c["chosenDefaults"]))
            lines += ["    " + line for line in assumption_lines(c["chosenDefaults"])]
        lines += ["    " + line for line in window_lines(c.get("windowAnswers"))]
        if c.get("guessedKeys"):
            lines.append("    guessed keys: " + ", ".join(c["guessedKeys"][:12]) + (" ..." if len(c["guessedKeys"]) > 12 else ""))
        if c["nilReads"]:
            lines.append("    nil reads: " + ", ".join(c["nilReads"][:12]) + (" ..." if len(c["nilReads"]) > 12 else ""))
        if c.get("freshSavedReads"):
            lines.append("    initialized by the addon: " + ", ".join(c["freshSavedReads"]))
        if c.get("expectedAbsent"):
            lines.append("    tested fallbacks: " + ", ".join(c["expectedAbsent"]))
        if c.get("unverifiedAbsences"):
            lines.append("    unverified absences: " + ", ".join(c["unverifiedAbsences"]))
    return "\n".join(lines)

def strict_test_failures(got, manifests):
    """Proof-gate failures for ct test --strict (#474, #411): error-handler errors (not already failing a test),
    unmodeled stub calls (not typed defaults), and nil reads that are present in a uniquely matched local census manifest.
    Appends a warning to got['warnings'] when nil reads exist but no single manifest matches."""
    failures = []
    for cl in CLIENT_ALIAS:
        for e in got.get("handledErrors", {}).get(cl, []):
            if e.get("failedTest"):
                continue
            stack = (" (%s)" % e["stack"]) if e.get("stack") else ""
            failures.append("%s: error reached the error handler: %s%s" % (cl, e.get("message", ""), stack))
        for e in got.get("emptyCalls", {}).get(cl, []):
            if e.get("uiSourceError"):
                failures.append("%s: UI source failed for %s (%dx)" % (cl, e["name"], e.get("count", 1)))
            elif not e.get("defaulted"):
                failures.append("%s: unmodeled stub called: %s (%dx)" % (cl, e["name"], e.get("count", 1)))
        if cl in got.get("nilReads", {}):
            interface, names = got["nilReads"][cl]
            pool = [m for m in manifests if m.get("interface") == interface]
            build = got.get("builds", {}).get(cl)
            if len(pool) > 1 and build:
                matched = [m for m in pool if str(m.get("build")) == str(build)]
                if matched:
                    pool = matched
            if len(pool) == 1:
                m = pool[0]
                for n in sorted(set(names)):
                    if n in m["globals"]:
                        failures.append("%s: census global read as nil (build %s): %s" % (cl, m["build"], n))
            elif names:
                reason = "no census manifest for interface %s" % interface if not pool else "multiple census manifests match interface %s" % interface
                warn_msg = "strict: skipped nil-read check (%s)" % reason
                wlist = got.setdefault("warnings", {}).setdefault(cl, [])
                if warn_msg not in wlist:
                    wlist.append(warn_msg)
    return failures


XML_ILLEGAL_RE = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x84\x86-\x9f]")


def _xml_safe(text):
    return XML_ILLEGAL_RE.sub("", str(text))


def test_json(got, strict=False, strict_failures=None):
    """Structured JSON proof manifest for ct test --format json (#474)."""
    res = got["results"]
    bad = sum(not r["ok"] for r in res)
    sf = list(strict_failures or [])
    outputs = {"%s:%s" % (cl, rel): text for (cl, rel), text in sorted((got.get("outputs") or {}).items())}
    return {
        "format": 1,
        "ok": bad == 0 and len(sf) == 0,
        "strict": bool(strict),
        "passed": len(res) - bad,
        "failed": bad,
        "clients": list(got.get("clients") or []),
        "builds": dict(got.get("builds") or {}),
        "tests": [{k: v for k, v in r.items() if k != "fidelity"} for r in res],
        "outputs": outputs,
        "nilReads": {cl: {"interface": iface, "names": sorted(set(names))} for cl, (iface, names) in got.get("nilReads", {}).items()},
        "emptyCalls": dict(got.get("emptyCalls") or {}),
        "handledErrors": dict(got.get("handledErrors") or {}),
        "warnings": dict(got.get("warnings") or {}),
        "skipped": list(got.get("skipped") or []),
        "strictFailures": sf,
        **({"sharedLevel": got["sharedLevel"]} if got.get("sharedLevel") else {}),
        **({"needsLevel10": got["needsLevel10"]} if got.get("needsLevel10") else {}),
    }


def level10_report(client, names):
    """What a level 9 run used and cannot check, because it is proven to act differently with Blizzard's UI code. It changes no result."""
    if not names:
        return ""
    with open(os.path.join(ROOT, "tools", "clients", "level10-needs.json"), encoding="utf-8") as f:
        why = json.load(f)[client]
    return "\n".join(["%s: not checked: needs level 10 (docs/level-9-gaps.md)" % client] +
                     ["  %s: %s" % (n.replace("window ", ""), why.get(n, "")) for n in names])


def scenario_fidelity_lines(row):
    for kind, values in sorted(row.get("fidelity", {}).items()):
        for name in sorted(values):
            counts = values[name] if isinstance(values, dict) else {}
            detail = "".join(f" {k}={v}" for k, v in sorted(counts.items()))
            yield f"{row['client']} {row['scenario']} {kind} {name}{detail}"


def test_junit(got, strict_failures=None, *, scenarios=(), confidence=None):
    """JUnit XML report for ct test --format junit (#474)."""
    from xml.etree import ElementTree as ET
    res = got["results"]
    sf = list(strict_failures or [])
    total = len(res) + len(sf)
    failed = sum(not r["ok"] for r in res) + len(sf)
    suite = ET.Element("testsuite", name="ct test", tests=str(total), failures=str(failed), skipped="0")
    builds = got.get("builds") or {}
    measured = got.get("measuredCalls") or {}
    if builds or any(measured.values()) or got.get("uiSourcePins") or scenarios or confidence:
        props = ET.SubElement(suite, "properties")
        for client, result in sorted((confidence or {}).items()):
            ET.SubElement(props, "property", name="confidence." + client, value=result["level"])
        for row in scenarios:
            key = _xml_safe(f"scenario.{row['client']}.{row['scenario']}")
            ET.SubElement(props, "property", name=key, value=row["status"])
        for cl, pin in sorted(got.get("uiSourcePins", {}).items()):
            ET.SubElement(props, "property", name="uiSourcePin." + cl, value=pin)
        for cl, b in sorted(builds.items()):
            ET.SubElement(props, "property", name=_xml_safe("build." + cl), value=_xml_safe(b))
        if builds:
            for cl, count in sorted(got.get("uiSourceProviders", {}).items()):
                ET.SubElement(props, "property", name="uiSourceProviders." + cl, value=str(count))
        for cl, apis in sorted(measured.items()):
            for api, counts in sorted(apis.items()):
                for kind in ("exact", "derived", "nearest", "current", "stale", "unknown", "redacted"):
                    name = _xml_safe(f"measuredCalls.{cl}.{api}.{kind}")
                    ET.SubElement(props, "property", name=name, value=str(counts.get(kind, 0)))
    for r in res:
        cls = _xml_safe("%s.%s" % (r["client"], r["file"]))
        case = ET.SubElement(suite, "testcase", classname=cls, name=_xml_safe(r["name"] or r["file"]))
        if not r["ok"]:
            ET.SubElement(case, "failure", message=_xml_safe(r.get("detail") or "failed"))
        if r.get("fidelity"):
            ET.SubElement(case, "system-out").text = _xml_safe("\n".join(scenario_fidelity_lines(r)))
    for msg in sf:
        smsg = _xml_safe(msg)
        case = ET.SubElement(suite, "testcase", classname="strict", name=smsg)
        ET.SubElement(case, "failure", message=smsg)
    outputs = got.get("outputs") or {}
    if outputs:
        chunks = ["%s %s:\n%s" % (cl, rel, text.rstrip("\n")) for (cl, rel), text in sorted(outputs.items())]
        ET.SubElement(suite, "system-out").text = _xml_safe("\n".join(chunks) + "\n")
    return '<?xml version="1.0" encoding="UTF-8"?>\n' + ET.tostring(suite, encoding="unicode") + "\n"


FLAVOR = {"classic-era": "era", "forever-camelot": "forever"}

def predictions(plan, addons, requirements=None):
    """What the offline block predicts for each plan step it names in offline.predicts, for each client the block has a TOC for.
    Returns {flavor: {step id: {"predicted": pass|fail, "offline": [ids], "why": text of the first failing case}}}. Needs luajit."""
    block = plan.get("offline") or {}
    if not block.get("predicts"):
        raise ValueError("the offline block has no predicts: add offline.predicts to link plan steps to offline steps")
    if not block.get("tocs"):
        raise ValueError("the offline block has no tocs: drift is counted for each client, so name a TOC for each")
    out = {}
    for fl in block["tocs"]:
        got = {i["step"]: i for i in offline_plan(plan, addons, requirements, None, fl)}
        if "offline.0" in got:
            raise RuntimeError("the offline block did not run on %s, so it predicts nothing: %s" % (fl, got["offline.0"]["why"] or got["offline.0"]["label"]))
        out[fl] = {}
        for sid, offs in block["predicts"].items():
            bad = [got.get(o) for o in offs if not got.get(o) or got[o]["result"] != "pass"]
            out[fl][sid] = {"predicted": "fail" if bad else "pass", "offline": list(offs), "why": (bad[0] or {}).get("why", "the offline step did not run") if bad else ""}
    return out

def test_predictions(got):
    """Build {flavor: {step_id: {predicted, offline, why}}} from addon_tests() results that declare predicts."""
    client_to_flavor = {"era": "classic-era", "forever": "forever-camelot"}
    by_fl = {}
    for r in got.get("results") or []:
        preds = r.get("predicts")
        if not preds:
            continue
        fl = client_to_flavor.get(r.get("client"), r.get("client"))
        slot = by_fl.setdefault(fl, {})
        label = "test:%s" % r.get("name")
        for sid in preds:
            cur = slot.setdefault(sid, {"predicted": "pass", "offline": [], "why": ""})
            cur["offline"].append(label)
            if not r.get("ok"):
                cur["predicted"] = "fail"
                if not cur["why"]:
                    cur["why"] = r.get("detail") or ("ct test failed: %s" % r.get("name"))
    return by_fl

def merge_predictions(plan_preds, test_preds):
    """Combine offline-block predictions and ct test predictions per flavor and step."""
    out = {fl: {sid: dict(v, offline=list(v["offline"])) for sid, v in steps.items()} for fl, steps in (plan_preds or {}).items()}
    for fl, steps in (test_preds or {}).items():
        if FLAVOR.get(fl) in out:
            fl = FLAVOR[fl]
        slot = out.setdefault(fl, {})
        for sid, v in steps.items():
            if sid not in slot:
                slot[sid] = dict(v, offline=list(v["offline"]))
            else:
                slot[sid]["offline"] = slot[sid]["offline"] + list(v["offline"])
                if v["predicted"] == "fail":
                    slot[sid]["predicted"] = "fail"
                    if not slot[sid]["why"]:
                        slot[sid]["why"] = v["why"]
    return out

def capture_drift_commands(rep, empty_calls=None, nil_reads=None):
    """Build ready-to-run /ctp record Name(args) commands for drifting steps and observed empty calls (and list missing globals separately)."""
    by_flavor = {}
    flavor_to_client = {"classic-era": "era", "forever-camelot": "forever"}
    for d in rep.get("drift") or []:
        fl = d["flavor"]
        entry = by_flavor.setdefault(fl, {"steps": [], "commands": [], "missingGlobals": []})
        entry["steps"].append({"step": d["step"], "run": d["run"], "predicted": d["predicted"], "actual": d["actual"], "why": d.get("why", "")})
    for fl, entry in by_flavor.items():
        cl = flavor_to_client.get(fl, fl)
        seen = set()
        for e in (empty_calls or {}).get(cl, []) or (empty_calls or {}).get(fl, []):
            if not isinstance(e, dict) or not e.get("name") or e["name"] in seen:
                continue
            commands, _ = probe_lines([e])
            if commands:
                seen.add(e["name"])
                entry["commands"].extend(commands)
        raw_nils = (nil_reads or {}).get(cl) if cl in (nil_reads or {}) else (nil_reads or {}).get(fl)
        if isinstance(raw_nils, (list, tuple)) and len(raw_nils) == 2 and isinstance(raw_nils[1], (list, tuple, set)):
            nil_names = sorted(str(x) for x in raw_nils[1])
        else:
            nil_names = sorted(str(x) for x in (raw_nils or []))
        for n in nil_names:
            if n and n not in entry["missingGlobals"]:
                entry["missingGlobals"].append(n)
    return by_flavor

def capture_drift_text(captured):
    if not captured:
        return "No drift detected; no /ctp record commands needed."
    lines = []
    for fl, info in sorted(captured.items()):
        lines.append("[%s] %d drifting step(s):" % (fl, len(info["steps"])))
        for s in info["steps"]:
            lines.append("  - %s (run %s: predicted %s, actual %s)%s" % (s["step"], s["run"], s["predicted"], s["actual"], ": " + s["why"] if s["why"] else ""))
        if info["commands"]:
            lines.append("  Run in-game to capture live API answers:")
            for cmd in info["commands"]:
                lines.append("    %s" % cmd)
        else:
            lines.append("  No recordable calls found. Check the step log and mock any missing answers.")
        if info.get("missingGlobals"):
            lines.append("  Missing globals read as nil: " + ", ".join(info["missingGlobals"]))
    return "\n".join(lines)

def client_census_diff(old_data, new_data):
    """Compare two client census snapshots and summarize added/removed APIs, widgets, enums, cvars, frames, and templates."""
    def _set_diff(a, b):
        sa, sb = set(a), set(b)
        return {"added": sorted(sb - sa), "removed": sorted(sa - sb)}
    old_fn, new_fn = old_data.get("functions") or [], new_data.get("functions") or []
    old_ns, new_ns = old_data.get("namespaces") or {}, new_data.get("namespaces") or {}
    ns_changed = {}
    for ns in sorted(set(old_ns) & set(new_ns)):
        d = _set_diff(old_ns[ns], new_ns[ns])
        if d["added"] or d["removed"]:
            ns_changed[ns] = d
    old_w, new_w = old_data.get("widgets") or {}, new_data.get("widgets") or {}
    w_changed = {}
    for w in sorted(set(old_w) & set(new_w)):
        d = _set_diff(old_w[w], new_w[w])
        if d["added"] or d["removed"]:
            w_changed[w] = d
    old_cv, new_cv = old_data.get("cvars") or {}, new_data.get("cvars") or {}
    cv_changed = {k: {"old": old_cv[k], "new": new_cv[k]} for k in sorted(set(old_cv) & set(new_cv)) if old_cv[k] != new_cv[k]}
    return {
        "meta": {
            "client": new_data.get("client") or old_data.get("client"),
            "oldBuild": old_data.get("build"), "newBuild": new_data.get("build"),
            "oldInterface": old_data.get("interface"), "newInterface": new_data.get("interface"),
        },
        "functions": _set_diff(old_fn, new_fn),
        "namespaces": {"added": sorted(set(new_ns) - set(old_ns)), "removed": sorted(set(old_ns) - set(new_ns)), "changed": ns_changed},
        "widgets": {"added": sorted(set(new_w) - set(old_w)), "removed": sorted(set(old_w) - set(new_w)), "changed": w_changed},
        "enums": _set_diff((old_data.get("enums") or {}).keys(), (new_data.get("enums") or {}).keys()),
        "cvars": {"added": sorted(set(new_cv) - set(old_cv)), "removed": sorted(set(old_cv) - set(new_cv)), "changed": cv_changed},
        "frames": _set_diff((old_data.get("frames") or {}).keys(), (new_data.get("frames") or {}).keys()),
        "templateNames": _set_diff((old_data.get("templateNames") or {}).keys(), (new_data.get("templateNames") or {}).keys()),
    }

def client_census_diff_text(rep, cap=20):
    m = rep["meta"]
    lines = ["Census diff (%s): %s (%s) -> %s (%s)" % (m.get("client") or "?", m.get("oldBuild"), m.get("oldInterface"), m.get("newBuild"), m.get("newInterface"))]
    def _fmt(label, added, removed):
        if not added and not removed:
            return
        lines.append("  %s: +%d / -%d" % (label, len(added), len(removed)))
        if added:
            tail = " (+%d more)" % (len(added) - cap) if len(added) > cap else ""
            lines.append("    added: " + ", ".join(added[:cap]) + tail)
        if removed:
            tail = " (+%d more)" % (len(removed) - cap) if len(removed) > cap else ""
            lines.append("    removed: " + ", ".join(removed[:cap]) + tail)
    _fmt("functions", rep["functions"]["added"], rep["functions"]["removed"])
    _fmt("namespaces", rep["namespaces"]["added"], rep["namespaces"]["removed"])
    for ns, d in sorted(rep["namespaces"]["changed"].items()):
        _fmt("namespace " + ns, d["added"], d["removed"])
    _fmt("widgets", rep["widgets"]["added"], rep["widgets"]["removed"])
    for w, d in sorted(rep["widgets"]["changed"].items()):
        _fmt("widget " + w, d["added"], d["removed"])
    _fmt("enums", rep["enums"]["added"], rep["enums"]["removed"])
    _fmt("cvars", rep["cvars"]["added"], rep["cvars"]["removed"])
    if rep["cvars"]["changed"]:
        lines.append("  cvars changed: %d" % len(rep["cvars"]["changed"]))
    _fmt("frames", rep["frames"]["added"], rep["frames"]["removed"])
    _fmt("templateNames", rep["templateNames"]["added"], rep["templateNames"]["removed"])
    if len(lines) == 1:
        lines.append("  No differences.")
    return "\n".join(lines)

def drift_report(preds, runs, addon=None, title=None, version=None):
    """Compare predictions with real runs. A run counts for a flavor by its client. Only a step the run judged (pass, partial, fail)
    is compared: an unverified or skipped step is not a miss, and a partial counts as a pass. version, when given, leaves out a run that
    tested another addon version (its result says nothing about this checkout). Returns {"flavors": {flavor: {matched, total, score}}, "drift": [entries], "leftOut": [run ids]}."""
    ms = [m for m in models(runs) if (addon is None or m["addon"] == addon) and (title is None or m["plan"] == title)]
    left = [m["runId"] for m in ms if version is not None and m["targetVersion"] != version]
    stale = collections.Counter(FLAVOR.get(m["client"]) for m in ms if m["runId"] in left)
    ms = [m for m in ms if m["runId"] not in left]
    flavors, outcomes, counts, drift = {}, {}, {}, []
    for fl, steps in preds.items():
        tot = hit = partial_n = failed_n = 0
        count = dict.fromkeys(DRIFT_COUNTS, 0)
        seen_sids = set()
        for m in ms:
            if FLAVOR.get(m["client"]) != FLAVOR.get(fl, fl):
                continue
            for s in m["steps"]:
                p = steps.get(s["id"])
                actual = {"pass": "pass", "partial": "pass", "fail": "fail"}.get(s["result"])
                if not p or not actual:
                    continue
                seen_sids.add(s["id"])
                tot += 1
                if s["result"] == "partial":
                    partial_n += 1
                    count["partial"] += 1
                else:
                    count["predictedPass" if p["predicted"] == "pass" else "predictedFail"] += 1
                    if p["predicted"] != actual:
                        count["wrongPass" if actual == "fail" else "wrongFail"] += 1
                if s["result"] == "fail":
                    failed_n += 1
                if p["predicted"] == actual:
                    hit += 1
                else:
                    drift.append({"flavor": fl, "run": m["runId"], "step": s["id"], "predicted": p["predicted"], "actual": actual,
                                  "offline": p["offline"], "why": p["why"] or s["reason"]})
        missing_n = len(set(steps.keys()) - seen_sids)
        count["noResult"] = missing_n
        counts[fl] = count
        flavors[fl] = {"matched": hit, "total": tot, "score": round(hit / tot, 3) if tot else None}
        outcomes[fl] = {"partial": partial_n, "failed": failed_n, "missing": missing_n, "stale": stale[FLAVOR.get(fl, fl)]}
    return {"flavors": flavors, "outcomes": outcomes, "counts": counts, "drift": drift, "leftOut": left}

# Strict counts of one drift report (#1085). A partial result is neither a pass nor a failure here. noResult counts predicted
# steps that no compared run judged.
DRIFT_COUNTS = ("predictedPass", "wrongPass", "predictedFail", "wrongFail", "partial", "noResult")

def drift_total(reports):
    """Add up the counts of ct drift JSON reports for each client. Holds totals only: no addon, plan, step or run."""
    clients = {}
    for rep in reports:
        if not isinstance(rep, dict) or not isinstance(rep.get("counts"), dict):
            raise ValueError("not a ct drift JSON report with counts: write it again with this ct.py")
        for fl, counts in rep["counts"].items():
            if FLAVOR.get(fl, fl) not in CLIENT_ALIAS or any(type(counts.get(k)) is not int or counts[k] < 0 for k in DRIFT_COUNTS) \
                    or any(counts["wrong" + k] > counts["predicted" + k] for k in ("Pass", "Fail")):
                raise ValueError("the counts of a ct drift JSON report are not valid")
            total = clients.setdefault(FLAVOR.get(fl, fl), dict.fromkeys(("reports",) + DRIFT_COUNTS, 0))
            total["reports"] += 1
            for key in DRIFT_COUNTS:
                total[key] += counts[key]
    for total in clients.values():
        for kind in ("Pass", "Fail"):
            n = total["predicted" + kind]
            total["wrong%sRate" % kind] = round(total["wrong" + kind] / n, 3) if n else None
    return {"clients": clients}

def drift_total_text(rep):
    out = []
    for cl, t in sorted(rep["clients"].items()):
        def rate(kind):
            n = t["predicted" + kind]
            return "%d of %d (%.1f%%)" % (t["wrong" + kind], n, 100 * t["wrong" + kind] / n) if n else "none compared"
        out.append("%s: %d report(s), %d prediction(s) compared" % (cl, t["reports"], t["predictedPass"] + t["predictedFail"]))
        out.append("  passed offline, failed in the game: " + rate("Pass"))
        out.append("  failed offline, passed in the game: " + rate("Fail"))
        out.append("  not compared: %d partial, %d without a live result" % (t["partial"], t["noResult"]))
    return "\n".join(out) or "no predictions"

def evidence_conflict(status):
    return status not in ("matched", "open-matched", "missing") and not status.startswith("stale-")


def outcome_matches_assertion(outcome, assertion):
    """Check recorded identity fields from Evidence.baseDetail. Passing checks usually omit them."""
    if any(key in outcome and outcome[key] != assertion.get(key) for key in ("kind", "source", "label")):
        return False
    scope = assertion.get("scope", "attempt")
    # Run-scoped checks store since instead of scope for compatibility with older readers.
    return (("since" not in outcome or outcome["since"] == scope == "run")
            and ("scope" not in outcome or scope != "run" and outcome["scope"] == scope))


def required_assertion_indices(step):
    return [i for i, a in enumerate(step.get("assertions") or []) if not a.get("diagnostic")]


def drift_evidence(preds, runs, plan, version, builds, *, pending_steps=None, pending_by_run=None):
    """Check each prediction against finished runs and conflicting open attempts from the compiled plan and client build."""
    digest = encode(plan).split("!")[2]
    steps = {st["id"]: st for sec in plan["sections"] for st in sec["steps"]}
    categories = step_categories(plan)
    positions = {sid: i for i, sid in enumerate(steps)}
    order_conflicts = {rid: saved_order_conflicts(run, positions) for rid, run in runs.items()
                       if run.get("planDigest") == digest}
    complete_runs = {rid for rid, run in runs.items() if finished(run, plan)}
    rows = []
    for fl, predictions_for_client in preds.items():
        client = CLIENT_ALIAS.get(fl, fl)
        build = builds[FLAVOR[client]]
        for sid, prediction in predictions_for_client.items():
            compared = False
            for rid, run in sorted(runs.items()):
                if (run.get("client"), run.get("addon"), run.get("planTitle")) != (client, plan["addon"], plan["title"]):
                    continue
                rec = (run.get("steps") or {}).get(sid)
                if not rec or (rec.get("verdict") == "deselected" and not rec.get("attempts")):
                    continue
                is_finished = rid in complete_runs
                disputed = selection_conflict(run, sid, categories.get(sid), order_conflicts.get(rid, ()))
                attempts = rec.get("attempts") or []
                if not is_finished and rec.get("verdict") == "pending" and not awaiting_retry(rec):
                    # Only a current, consistently selected card can be resumed.
                    attempt = attempts[-1] if attempts else {}
                    if (run.get("targetVersion") != version or run.get("planDigest") != digest
                            or not attempt_on_build(attempt, run, build)):
                        continue
                    if not disputed:
                        if pending_steps is not None:
                            pending_steps.add(sid)
                        if pending_by_run is not None:
                            pending_by_run.setdefault((build, rid), set()).add(sid)
                        continue
                else:
                    attempt = next((a for a in reversed(attempts) if a.get("verdict")), {})
                row = {"client": fl, "step": sid, "run": rid, "attempt": attempt.get("n"), "predicted": prediction["predicted"]}
                rows.append(row)
                if run.get("targetVersion") != version:
                    row["status"] = "stale-version"
                elif run.get("planDigest") != digest:
                    row["status"] = "stale-plan"
                elif not attempt_on_build(attempt, run, build):
                    row["status"] = "stale-build"
                else:
                    compared = compared or is_finished
                    result, _ = classify(rec)
                    step = steps.get(sid, {})
                    player = "player" in (step.get("verify") or []) and not step.get("auto")
                    assertions = step.get("assertions") or []
                    outcomes = attempt.get("outcomes") or []
                    required = required_assertion_indices(step)
                    if disputed:
                        row["status"] = "selection-conflict"
                    elif attempt.get("evidence") == "contradicts" or attempt.get("claimed", result) != result and result == "fail":
                        row["status"] = "contradicted"
                    elif result not in ("pass", "fail"):
                        row["status"] = result
                    elif not settled_attempts(run, attempts):
                        row["status"] = "unverified"
                    elif result == "pass" and (attempt.get("claimed", "pass") != "pass"
                            or attempt.get("evidence", "matched") != "matched"
                            or rec.get("evidence", "matched") != "matched"):
                        row["status"] = "unverified"
                    elif step.get("auto") and attempt.get("by") != "auto":
                        row["status"] = "unverified"
                    elif player and (attempt.get("by") not in (None, "player") or attempt.get("claimed") != result):
                        row["status"] = "unverified"
                    elif rec.get("verdict") != attempt.get("verdict") or not required or len(outcomes) != len(assertions):
                        row["status"] = "unverified"
                    elif any(outcomes[i].get("diagnostic") or outcomes[i].get("result") not in ("pass", "fail")
                             or not outcome_matches_assertion(outcomes[i], assertions[i]) for i in required):
                        row["status"] = "unverified"
                    elif (result == "fail") != any(outcomes[i]["result"] == "fail" for i in required) or result != rec["verdict"]:
                        row["status"] = "contradicted"
                    else:
                        row["status"] = "matched" if result == prediction["predicted"] else "mismatch"
                    if not is_finished:
                        row["status"] = "open-" + row["status"]
            if not compared:
                rows.append({"client": fl, "step": sid, "status": "missing"})
    complete = bool(preds) and all(preds.values()) and all(not evidence_conflict(r["status"]) and r["status"] != "missing" for r in rows)
    return {"complete": complete, "planDigest": digest, "builds": builds, "version": version, "rows": rows}


def drift_text(rep):
    out = []
    if "evidence" in rep:
        out.append("Evidence " + ("complete" if rep["evidence"]["complete"] else "incomplete"))
        conflicts = rep["evidence"].get("conflictingRevisions")
        if conflicts:
            out.append("  %d conflicting revision(s). Inspect ct status before verification." % conflicts)
        unreadable = rep["evidence"].get("unreadableRevisions")
        if unreadable:
            out.append("  %d unreadable revision(s). Check the evidence folder." % unreadable)
        statuses = collections.defaultdict(lambda: collections.defaultdict(set))
        for row in rep["evidence"]["rows"]:
            statuses[row["client"]][row["step"]].add(row["status"])
        for client, steps in sorted(statuses.items()):
            matched = sum("matched" in results and not any(map(evidence_conflict, results)) for results in steps.values())
            out.append(f"{client}: {matched} of {len(steps)} steps have matching current evidence")
        for row in rep["evidence"]["rows"]:
            out.append("  %s  %s  %s  %s" % (row["client"], row.get("run", "-"), row["step"], row["status"]))
        out.append("Historical comparison (partial counts as pass)")
    for fl, s in sorted(rep["flavors"].items()):
        out.append("%s: %s" % (fl, "%d of %d predictions matched (%.0f%%)" % (s["matched"], s["total"], 100 * s["score"]) if s["total"] else "no run to compare"))
    if rep.get("leftOut"):
        out.append("left out, another addon version: " + ", ".join(rep["leftOut"]))
    for d in rep["drift"]:
        out.append("  drift  %s  %s  %s  predicted %s, the run %s (%s): %s" % (d["flavor"], d["run"], d["step"], d["predicted"], d["actual"], ", ".join(d["offline"]), d["why"]))
    return "\n".join(out)

# ---------------------------------------------------------------- evidence harvest

# ---------------------------------------------------------------- saved-variables reader (no luajit)
# Reads the subset of Lua the game writes to SavedVariables and gives the JSON text tools/sv2json.lua gives: the same
# array test, string keys, depth limit and canonical encoder (CheckThat/Model/Json.lua). Strings stay bytes, as in Lua.

class SVError(ValueError):
    pass

_SV_NUM = re.compile(rb"0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?")
_SV_NAME = re.compile(rb"[A-Za-z_][A-Za-z0-9_]*")
_SV_LONG = re.compile(rb"\[(=*)\[")
_SV_STOP = {34: re.compile(rb'["\\\r\n]'), 39: re.compile(rb"['\\\r\n]")}
_SV_ESC = {ord(k): v for k, v in (("n", 10), ("t", 9), ("r", 13), ("a", 7), ("b", 8), ("f", 12), ("v", 11), ("\\", 92), ('"', 34), ("'", 39), ("\n", 10))}

class _SVParser:
    def __init__(self, data):
        self.s, self.i = data, 0

    def fail(self, msg):
        raise SVError("%s at byte %d" % (msg, self.i))

    def skip(self):
        s = self.s
        while self.i < len(s):
            c = s[self.i]
            if c in b" \t\r\n":
                self.i += 1
            elif s.startswith(b"--", self.i):
                m = _SV_LONG.match(s, self.i + 2)
                if m:
                    end = s.find(b"]" + m.group(1) + b"]", m.end())
                    if end < 0:
                        self.fail("unfinished long comment")
                    self.i = end + len(m.group(1)) + 2
                else:
                    nl = s.find(b"\n", self.i)
                    self.i = len(s) if nl < 0 else nl
            else:
                break

    def long_string(self, m):
        close = b"]" + m.group(1) + b"]"
        end = self.s.find(close, m.end())
        if end < 0:
            self.fail("unfinished long string")
        body = self.s[m.end():end]
        self.i = end + len(close)
        return body[1:] if body.startswith(b"\r\n") else body[1:] if body.startswith(b"\n") else body

    def string(self):
        s, q = self.s, self.s[self.i]
        self.i += 1
        stop = _SV_STOP[q].search
        out = bytearray()
        while True:
            end = stop(s, self.i)
            if not end:
                self.i = len(s)
                self.fail("unfinished string")
            start, self.i = self.i, end.start()
            c = s[self.i]
            if c == q:
                self.i += 1
                return bytes(out) + s[start:self.i - 1]
            if c != 92:
                self.fail("unfinished string")
            out.extend(s[start:self.i])
            self.i += 1
            e = s[self.i] if self.i < len(s) else None
            if e is None:
                self.fail("unfinished string")
            if e in (10, 13):   # backslash and a line break: LF, CR, CRLF or LFCR is one newline, as in Lua 5.1
                self.i += 1
                if self.i < len(s) and s[self.i] in (10, 13) and s[self.i] != e:
                    self.i += 1
                out.append(10)
            elif e in _SV_ESC:
                out.append(_SV_ESC[e]); self.i += 1
            elif 48 <= e <= 57:
                m = re.compile(rb"\d{1,3}").match(s, self.i)
                if int(m.group()) > 255:
                    self.fail("escape sequence too large")
                out.append(int(m.group())); self.i = m.end()
            elif e == 120:   # \xXX
                m = re.compile(rb"[0-9a-fA-F]{2}").match(s, self.i + 1)
                if not m:
                    self.fail("hexadecimal digit expected")
                out.append(int(m.group(), 16)); self.i = m.end()
            elif e == 122:   # \z skips the white space after it
                self.i += 1
                while self.i < len(s) and s[self.i] in b" \t\r\n\f\v":
                    self.i += 1
            else:
                self.fail("invalid escape sequence")

    def value(self):
        self.skip()
        s = self.s
        if self.i >= len(s):
            self.fail("value expected")
        c = s[self.i]
        if c == 123:
            return self.table()
        if c in b"\"'":
            return self.string()
        m = _SV_LONG.match(s, self.i) if c == 91 else None
        if m:
            return self.long_string(m)
        neg = c == 45
        if neg:
            self.i += 1; self.skip(); c = s[self.i] if self.i < len(s) else 0
        if c in b"0123456789." and (m := _SV_NUM.match(s, self.i)):
            self.i = m.end()
            t = m.group()
            v = float(int(t, 16)) if t[:2] in (b"0x", b"0X") else float(t)
            return -v if neg else v
        if neg:
            self.fail("number expected")
        m = _SV_NAME.match(s, self.i)
        if m and m.group() in (b"true", b"false", b"nil"):
            self.i = m.end()
            return {b"true": True, b"false": False, b"nil": None}[m.group()]
        self.fail("unsupported value")

    def table(self):
        s = self.s
        self.i += 1
        t, n = {}, 0
        while True:
            self.skip()
            if self.i >= len(s):
                self.fail("unfinished table")
            if s[self.i] == 125:
                self.i += 1
                return t
            key = None
            m = _SV_LONG.match(s, self.i) if s[self.i] == 91 else None
            if s[self.i] == 91 and not m:
                self.i += 1
                key = self.value(); self.skip()
                if s[self.i:self.i + 1] != b"]":
                    self.fail("] expected")
                self.i += 1; self.skip()
                if s[self.i:self.i + 1] != b"=":
                    self.fail("= expected")
                self.i += 1
                if key is None:
                    self.fail("nil key")
                if isinstance(key, bool):
                    key = ("bool", key)   # True == 1.0 in a dict: keep the two apart
                val = self.value()
            else:
                nm = _SV_NAME.match(s, self.i)
                after = nm and s[nm.end():].lstrip(b" \t\r\n")[:2]
                if nm and after[:1] == b"=" and after != b"==" and nm.group() not in (b"true", b"false", b"nil"):
                    key = nm.group(); self.i = nm.end(); self.skip(); self.i += 1
                    val = self.value()
                else:
                    n += 1; key = float(n)
                    val = self.value()
            if val is None:
                t.pop(key, None)
            else:
                t[key] = val
            self.skip()
            if s[self.i:self.i + 1] in (b",", b";"):
                self.i += 1
            elif s[self.i:self.i + 1] != b"}":
                self.fail("} expected")

def sv_globals(data):
    """{name: value} for each global the file assigns. Tables are dicts keyed by bytes, bool or float."""
    p, env = _SVParser(data), {}
    while True:
        p.skip()
        if p.i >= len(data):
            return env
        m = _SV_NAME.match(data, p.i)
        if not m:
            p.fail("name expected")
        p.i = m.end(); p.skip()
        if data[p.i:p.i + 1] != b"=" or data[p.i:p.i + 2] == b"==":
            p.fail("= expected")
        p.i += 1
        v = p.value()
        if v is None:
            env.pop(m.group(), None)
        else:
            env[m.group()] = v
        p.skip()
        if data[p.i:p.i + 1] == b";":
            p.i += 1

def _sv_tostring(k):
    if isinstance(k, bytes):
        return k
    if isinstance(k, tuple):
        return b"true" if k[1] else b"false"
    return (b"%.14g" % k)

def _sv_is_array(t):
    return all(float(i) in t for i in range(1, len(t) + 1))

def _sv_norm(v, depth):
    if not isinstance(v, dict):
        return v
    if depth > 30:
        return None
    # Children first: a table is an array only when the keys that survive are exactly 1..N (as in sv2json.lua).
    kept = {k: n for k, x in v.items() if (n := _sv_norm(x, depth + 1)) is not None}
    if _sv_is_array(kept):
        return kept
    # Two keys with one tostring ([1] and ["1"]): a string key beats a number, a number beats a boolean, the greater number wins.
    def rank(k):
        return (2, 0) if isinstance(k, bytes) else (0, 0) if isinstance(k, tuple) else (1, k)
    out, best = {}, {}
    for k, x in kept.items():
        s = _sv_tostring(k)
        if s not in best or rank(k) > best[s]:
            best[s], out[s] = rank(k), x
    return out

def _sv_enc_string(s):
    try:
        text = s.decode("utf-8")
    except UnicodeDecodeError:
        # Json.lua advances one byte per invalid sequence. "replace" can swallow several bytes.
        text = re.sub(r"[\udc80-\udcff]", "\ufffd", s.decode("utf-8", "surrogateescape"))
    return json.dumps(text)

def _sv_enc(v, out, depth):
    if depth > 40:
        raise SVError("too deep")
    if isinstance(v, bytes):
        out.append(_sv_enc_string(v))
    elif isinstance(v, bool):
        out.append("true" if v else "false")
    elif isinstance(v, float):
        if v != v or v in (float("inf"), float("-inf")):
            raise SVError("bad number")
        out.append("%d" % v if v == int(v) and abs(v) < 1e15 else "%.14g" % v)
    elif isinstance(v, dict):
        if _sv_is_array(v):
            out.append("[")
            for i in range(1, len(v) + 1):
                if i > 1:
                    out.append(",")
                _sv_enc(v[float(i)], out, depth + 1)
            out.append("]")
        else:
            if not all(isinstance(k, bytes) for k in v):
                raise SVError("non-string key")
            out.append("{")
            for j, k in enumerate(sorted(v)):
                if j:
                    out.append(",")
                out.append(_sv_enc_string(k) + ":")
                _sv_enc(v[k], out, depth + 1)
            out.append("}")
    else:
        raise SVError("cannot encode")

def sv_text(path):
    """The canonical JSON text of every global in a saved-variables file: what sv2json.lua prints, without the final newline."""
    with open(path, "rb") as fh:
        env = sv_globals(fh.read())
    top = {k: n for k, v in env.items() if (n := _sv_norm(v, 0)) is not None}
    out = []
    _sv_enc(top, out, 0)
    return "".join(out)

def sv_json(path):
    return json.loads(sv_text(path))


RECORDING_FORMAT = 1
RECORDING_REV = 5   # 2: a call may carry "window". 3: a label may start with a scene name ("gear:GetMerchantItemInfo(1)"). 4: a call may carry "source"
                    # (not recorded in game: taken from Blizzard source, the wiki, a game-data table, or authored). 5: a return or an argument may be a table
                    # (a JSON object, or a list for a Lua array). format stays 1, because a released runner rejects any other value.
RECORDING_SOURCES = ("source", "wiki", "database", "authored")
SIGNATURES = os.path.join(ROOT, "tools", "recordings", "signatures.json")

def _rtype(v):
    return "boolean" if isinstance(v, bool) else "number" if isinstance(v, (int, float)) else "string" if isinstance(v, str) \
        else "table" if isinstance(v, (dict, list)) else type(v).__name__

def from_shape(s):
    """(value, problem) from one value CTProbe's shape() stored. A nil is None, a table a dict, or a list when its keys are 1..n. problem
    names what cannot go in a recording: a table copied in part (cut), or a function or userdata anywhere in it."""
    t = s.get("type")
    if t == "nil":
        return None, None
    if t in ("function", "userdata", "thread"):
        return None, "a %s" % t
    if t != "table":
        return anonymize_link(s.get("value")), None
    raw = s.get("value")
    if raw == []:   # the saved-variables reader gives an empty Lua table as a list
        raw = {}
    if s.get("cut") or not isinstance(raw, dict):
        return None, "a table cut short"
    out = {}
    for k, sub in raw.items():
        v, problem = from_shape(sub)
        if problem:
            return None, problem
        if v is not None:   # a nil field is a missing key, as in Lua
            out[k] = v
    if out and all(k.isdigit() for k in out) and sorted(int(k) for k in out) == list(range(1, len(out) + 1)):
        return [out[str(i)] for i in range(1, len(out) + 1)], None
    return out, None

SCALARS = ("string", "number", "boolean")

def value_problems(v, want, structures, where):
    """What in one value does not fit a signature type: a scalar type, a structure name (its fields; "?" marks one that may be missing; an
    unknown field is named too), or list<type>."""
    if want in SCALARS:
        return [] if _rtype(v) == want else ["%s is a %s, the signature says %s" % (where, _rtype(v), want)]
    if want.startswith("list<") and want.endswith(">"):
        if v == {}:   # an empty Lua table reads back as an object
            v = []
        if not isinstance(v, list):
            return ["%s is a %s, the signature says %s" % (where, _rtype(v), want)]
        return [p for i, x in enumerate(v, 1) for p in value_problems(x, want[5:-1], structures, "%s[%d]" % (where, i))]
    fields = structures.get(want)
    if fields is None:
        return ["%s: the signature names %s, which is not in structures" % (where, want)]
    if not isinstance(v, dict):
        return ["%s is a %s, the signature says %s" % (where, _rtype(v), want)]
    out = ["%s.%s is not a field of %s" % (where, k, want) for k in sorted(v) if k not in fields]
    for name, t in fields.items():
        optional = t.endswith("?")
        if name not in v:
            if not optional:
                out.append("%s.%s is missing" % (where, name))
            continue
        out += value_problems(v[name], t.rstrip("?"), structures, "%s.%s" % (where, name))
    return out

def signature_problems(client, label, call, sigs, structures=None):
    """What in a recorded call does not fit tools/recordings/signatures.json for this client: more returns than the call has, a nil where
    none may be, a 1-or-nil answer that is something else, or a value of another type. [] when it fits or the api has no signature."""
    s = (sigs.get(call.get("api")) or {}).get(client)
    if not s:
        return []
    n, names, types = call.get("n", 0), s["returns"], s["types"]
    if n == 0 and s.get("emptyOk"):
        return []
    out = []
    if n > len(names):
        out.append("%d returns, the signature has %d" % (n, len(names)))
    nils, may_nil, one = set(call.get("nils") or []), set(s.get("nilable") or []), set(s.get("oneornil") or [])
    for i, v in enumerate(call.get("returns") or [], 1):
        if i > len(names):
            break
        if i in nils:
            if i not in may_nil and i not in one:
                out.append("return %d (%s) is nil" % (i, names[i - 1]))
        elif i in one:
            if v != 1 or isinstance(v, bool):
                out.append("return %d (%s) answers 1 or nil, got %r" % (i, names[i - 1], v))
        else:
            out += value_problems(v, types[i - 1], structures or {}, "return %d (%s)" % (i, names[i - 1]))
    return out

def load_signatures(with_structures=False):
    with open(SIGNATURES, encoding="utf-8") as f:
        data = json.load(f)
    return (data["apis"], data.get("structures") or {}) if with_structures else data["apis"]
RECORDING_WINDOWS = ("merchant", "trainer", "auction")
# Returns that name another player: 1-based positions, blanked in a recording. GetAuctionItemInfo: highBidder, bidderFullName, owner, ownerFullName.
REDACTED_RETURNS = {"GetAuctionItemInfo": (12, 13, 14, 15)}
# Fields of a table return that name other players: emptied (a list) or removed. C_AuctionHouse results list the sellers and the bidder.
REDACTED_FIELDS = {"GetItemSearchResultInfo": {"owners": [], "bidder": None}, "GetCommoditySearchResultInfo": {"owners": []}}
ITEM_LINK = re.compile(r"\|Hitem:([^|]*)\|h")

def anonymize_link(value):
    """An item link carries the looking player's level and specialization (fields 9 and 10 after the item id) and, on a random-suffix item, a
    uniqueID (field 8) that tells one copy from another. A recording keeps the item and empties those three fields, so it names no character."""
    if not isinstance(value, str):
        return value
    def blank(m):
        parts = m.group(1).split(":")
        for i in (7, 8, 9):
            if i < len(parts):
                parts[i] = ""
        return "|Hitem:" + ":".join(parts) + "|h"
    return ITEM_LINK.sub(blank, value)
# A label is a call, optionally after a scene name: CTProbe records a second vendor or trainer (gear, class) and money per window (merchant:GetMoney()).
CALL_LABEL = re.compile(r"^(?:[a-z]+:)?([A-Za-z_][\w.]*)\((.*)\)$")

def probe_recordings(sv_path):
    """(client, recording, skipped) from the CTProbeDB.fixtures that CTProbe's /ctp record saved. recording is {format, client, build, calls}
    with calls[label] = {api, args, returns, n, nils}: the arguments are parsed from the label (numbers and plain words), a nil return is a
    false placeholder listed in nils (the plan JSON has no null). skipped names each call left out and why: one that raised an error, a
    personal value (recorded by type only), a call on the player, an argument the label cannot give back exactly (a quoted string, nil),
    and a return that is a table or a function. A call with a window tag (recorded with a vendor, trainer or auction window open) keeps it, and an auction row loses the names of its bidder and seller."""
    db = sv_json(sv_path).get("CTProbeDB")
    if not isinstance(db, dict) or not isinstance(db.get("fixtures"), dict):
        raise ValueError("%s holds no CTProbeDB.fixtures: run /ctp record in game, then /reload" % sv_path)
    build_call = db["fixtures"].get("GetBuildInfo()")
    values = [v.get("value") for v in (build_call or {}).get("values", [])]
    if len(values) < 4 or not isinstance(values[3], (int, float)):
        raise ValueError("%s has no GetBuildInfo() recording, so the client is unknown" % sv_path)
    client = "forever" if values[3] >= 16000 else "era"
    calls, skipped = {}, []
    for label in sorted(db["fixtures"]):
        rec = db["fixtures"][label]
        m = CALL_LABEL.match(label)
        if "error" in rec:
            skipped.append((label, "the call raised an error in game: %s" % str(rec["error"])[:60])); continue
        if rec.get("typeOnly"):
            skipped.append((label, "a personal value, recorded by type only")); continue
        if not m:
            skipped.append((label, "the label is not a call")); continue
        short = m.group(1).rsplit(".", 1)[-1]
        if isinstance(rec.get("args"), list):   # a table argument (an auction itemKey): CTProbe stores the arguments with the call
            args, bad = [], None
            for s in rec["args"]:
                v, problem = from_shape(s) if isinstance(s, dict) else (None, "an argument CTProbe did not store")
                bad = bad or problem or ("a nil argument" if v is None else None)
                args.append(v)
            if bad:
                skipped.append((label, "an argument that cannot be stored: %s" % bad)); continue
            if "player" in args:
                skipped.append((label, "a call on the player")); continue
        else:
            parts = [p.strip() for p in m.group(2).split(",") if p.strip()]
            if "player" in parts:
                skipped.append((label, "a call on the player")); continue
            if any(not re.fullmatch(r"-?\d+(\.\d+)?|true|false|[A-Za-z_]\w*", p) for p in parts) or "nil" in parts:
                skipped.append((label, "an argument that cannot be read back exactly from the label")); continue
            args = []
            for part in parts:
                args.append(True if part == "true" else False if part == "false" else int(part) if re.fullmatch(r"-?\d+", part)
                            else float(part) if re.fullmatch(r"-?\d+\.\d+", part) else part)
        returns, nils, bad = [], [], None
        for i, v in enumerate(rec.get("values", []), 1):
            value, problem = from_shape(v)
            if problem:
                bad = problem; break
            if value is None:
                returns.append(False); nils.append(i); continue
            if isinstance(value, str) and i in REDACTED_RETURNS.get(short, ()):
                value = ""
            if isinstance(value, dict) and short in REDACTED_FIELDS:
                for field, blank in REDACTED_FIELDS[short].items():
                    if field in value:
                        if blank is None:
                            del value[field]
                        else:
                            value[field] = blank
            returns.append(value)
        if bad:
            skipped.append((label, "returns %s" % bad)); continue
        calls[label] = {"api": m.group(1), "args": args, "returns": returns, "n": int(rec.get("n", len(returns)))}
        if nils:
            calls[label]["nils"] = nils
        if rec.get("window") in RECORDING_WINDOWS:
            calls[label]["window"] = rec["window"]
    build = ".".join(str(x) for x in values[:2])
    return client, {"format": RECORDING_FORMAT, "rev": RECORDING_REV, "client": client, "build": build, "calls": calls}, skipped

def recording_shape(call):
    """What a recording entry says about a call: its arguments, how many values it returned, which of them were nil and the type of
    each other one. Two entries with the same shape describe the same call; their values may still differ."""
    return (call.get("args"), call.get("n"), sorted(call.get("nils") or []), [_rtype(v) for v in call.get("returns") or []])

def bundled_recording(client):
    """The calls of tools/recordings/<client>.json, or {} when these tools carry no recording for that client."""
    path = os.path.join(ROOT, "tools", "recordings", client + ".json")
    if not os.path.isfile(path):
        return {}
    with open(path, encoding="utf-8") as f:
        return json.load(f).get("calls") or {}

def contribution(client, rec):
    """(slice, lines) for a maintainer's review of a run: the recorded calls the bundled recording lacks or holds in another shape, and
    that fit signatures.json. A call that is already there is named, and so is one that does not fit its signature: that one needs a
    look at the signature before it can go in, so it stays out. The slice holds the calls alone, with the client and build of the run, and never `GetBuildInfo`, which the build line
    carries already."""
    sigs, structures = load_signatures(True)
    bundled = bundled_recording(client)
    take, lines = {}, []
    for label, call in sorted(rec["calls"].items()):
        if call.get("api") == "GetBuildInfo":   # the client detector, not a call a plan mocks: the slice names the build instead
            continue
        problems = signature_problems(client, label, call, sigs, structures)
        if problems:
            lines.append(("differs from signature", label, problems[0]))
            continue
        was = bundled.get(label)
        if was is None:
            take[label] = call; lines.append(("new", label, ""))
        elif recording_shape(was) != recording_shape(call):
            take[label] = call; lines.append(("changes", label, "the bundled entry has another shape"))
        else:
            lines.append(("already recorded", label, ""))
    return {"client": client, "build": rec["build"], "calls": take}, lines

def cmd_contribute(client, rec, skipped):
    """Print what a run offers the bundled recordings between markers, as a pull request body (docs/harvesting.md). Writes no file."""
    part, lines = contribution(client, rec)
    print("contribute: %d calls for %s (build %s), %d to send" % (len(rec["calls"]), client, rec["build"], len(part["calls"])))
    for kind, label, why in lines:
        print("  %-22s %s%s" % (kind, label, ": " + why if why else ""))
    for label, why in skipped:
        print("  left out               %s: %s" % (label, why))
    if not part["calls"]:
        print("contribute: nothing new: every call this run recorded is in tools/recordings/%s.json already" % client)
        return 0
    print("contribute: paste what is between the markers into a pull request against tools/recordings/%s.json, after the checklist in docs/harvesting.md" % client)
    print("---8<--- contribute:%s" % client)
    print(json.dumps(part, indent=1, sort_keys=True))
    print("---8<---")
    return 0

def cmd_suggest(a):
    """ct recordings --suggest FOLDER (#372): run the addon's ct tests and print the /ctp record lines for what answered nothing."""
    try:
        got = addon_tests(a.suggest, None if a.client == "both" else a.client, None, None, a.tests)
    except ValueError as e:
        print("error:", e, file=sys.stderr); return 2
    any_line = False
    for cl in ("era", "forever"):
        calls = got["emptyCalls"].get(cl)
        if not calls:
            continue
        lines, left = probe_lines(calls)
        if lines:
            print("%s: type these in game on %s, one at a time, then /reload and run ct recordings --src <CTProbe.lua> -o <folder> --merge:" % (cl, "Classic Era" if cl == "era" else "WoW Forever"))
        for l in lines:
            print("  " + l)
        for n, why in left:
            print("  left out %s: %s" % (n, why))
        any_line = any_line or bool(lines)
    if not any_line:
        print("suggest: nothing to record: no call that answered nothing can be recorded with CTProbe")
    return 0


HARVEST_KINDS = ("maps", "spells", "items", "atlases", "spellflags", "traits", "itemclasses", "widgets")
_ATLAS_NAME = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_\-.!:'()]{1,99}$")
_FIELD_NAME = re.compile(r"^[A-Za-z_][A-Za-z0-9_]{0,31}$")
_WIDGET_TOKEN = re.compile(r"^[A-Z][A-Z0-9_]{0,39}$")
_GAME_PATH = re.compile(r"^(?:Interface|Textures|Fonts)[\\/][A-Za-z0-9_\-. \\/]{0,250}$")
CAST_COUNT_TYPES = ("number", "boolean", "string", "table", "nil")

def _is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and v == v and v not in (float("inf"), float("-inf"))

def _is_text(v, limit=1000):
    return isinstance(v, str) and len(v) <= limit and not re.search(r"[\x00-\x08\x0b-\x1f]", v)

def _shape(v, spec):
    """Copy of v kept to spec, or None. spec: 'n' number, 'positiveInt' positive integer, 'nonnegativeInt' also allows zero, 's' game text, 'b' boolean, 'p' number or game path, 'nl' list of numbers, 'sn' text or number,
    {field: spec} fixed fields, ('map', spec) id-keyed table, ('list', spec). Any key or value the spec does not name is dropped: a rank, a loadout or
    a config name that a probe left in a table never reaches a file."""
    if spec == "n": return v if _is_num(v) else None
    if spec == "nonnegativeInt": return int(v) if _is_num(v) and v >= 0 and v % 1 == 0 else None
    if spec == "positiveInt": return int(v) if _is_num(v) and v > 0 and v % 1 == 0 else None
    if spec == "s": return v if _is_text(v) else None
    if spec == "b": return v if isinstance(v, bool) else None
    if spec == "p": return v if _is_num(v) or (isinstance(v, str) and _GAME_PATH.match(v)) else None
    if spec == "sn": return v if _is_num(v) or _is_text(v, 200) else None
    if spec == "nl":
        items = list(v.values()) if isinstance(v, dict) else v
        return [x for x in items if _is_num(x)][:20] if isinstance(items, list) else None
    if isinstance(spec, tuple) and spec[0] == "map":
        if isinstance(v, list):
            v = {str(i): x for i, x in enumerate(v, 1)}
        if not isinstance(v, dict):
            return None
        out = {}
        for k, x in v.items():
            if str(k).lstrip("-").isdigit():
                got = _shape(x, spec[1])
                if got is not None:
                    out[str(int(k))] = got
        return out
    if isinstance(spec, tuple) and spec[0] == "list":
        items = list(v.values()) if isinstance(v, dict) else v
        if not isinstance(items, list):
            return None
        return [g for g in (_shape(x, spec[1]) for x in items[:100]) if g is not None]
    if isinstance(spec, dict):
        if not isinstance(v, dict):
            return None
        out = {}
        for f, sub in spec.items():
            if f in v:
                got = _shape(v[f], sub)
                if got is not None:
                    out[f] = got
        return out
    return None

ITEM_REV2 = {"maxStack": "positiveInt", "minLevel": "nonnegativeInt", "sellPrice": "nonnegativeInt",
             "expansionID": "nonnegativeInt", "setID": "positiveInt", "isCraftingReagent": "b", "itemDescription": "s"}
ITEM_SPEC = {**ITEM_REV2, "name": "s", "quality": "n", "level": "n", "equipLoc": "s", "icon": "p", "classID": "n", "subClassID": "n", "bindType": "n", "nReturns": "n", "nilReturns": "nl",
             "family": "n", "spellName": "s", "spellID": "n", "usable": "b", "noMana": "b", "set": "sn", "isKeystone": "b"}
ATLAS_SPEC = {"width": "n", "height": "n", "leftTexCoord": "n", "rightTexCoord": "n", "topTexCoord": "n", "bottomTexCoord": "n", "tilesHorizontally": "b",
              "tilesVertically": "b", "rawSize": {"x": "n", "y": "n"}, "file": "p", "filename": "p"}
SPELLFLAG_SPEC = {"passive": "b", "harmful": "b", "helpful": "b", "hasRange": "b", "autoRepeat": "b", "important": "b", "usable": "b", "noMana": "b", "subtext": "s",
                  "description": "s", "baseCooldown": "n", "baseGcd": "n", "maxStacks": "n", "castCountType": "s",
                  "powerCost": ("list", {"type": "n", "cost": "n", "minCost": "n", "costPercent": "n", "costPerSec": "n"})}
TRAITS_SPEC = {
    "tabs": ("map", {"name": "s", "icon": "p", "background": "p", "talents": ("map", {"name": "s", "icon": "p", "tier": "n", "column": "n", "maxRank": "n", "exceptional": "b",
                                                                                      "prereqs": ("list", {"tier": "n", "column": "n"})})}),
    "specs": ("map", {"classID": "n", "index": "n", "name": "s", "icon": "p", "role": "s", "treeID": "n",
                      "nodes": ("map", {"type": "n", "maxRanks": "n", "posX": "n", "posY": "n", "flags": "n", "entryIDs": "nl"})}),
    "entries": ("map", {"definitionID": "n", "type": "n", "maxRanks": "n"}),
    "definitions": ("map", {"spellID": "n"}),
}
ITEMCLASS_SPEC = ("map", {"name": "s", "sub": ("map", {"name": "s", "isArmorType": "b"})})

def _widget_clean(v, key="", depth=0):
    """A widget reading as it may be kept: numbers, booleans, enum tokens, and the short words the probe writes under type, object and the section list."""
    if isinstance(v, bool): return v
    if _is_num(v): return v
    if isinstance(v, str):
        if _WIDGET_TOKEN.match(v) or (key in ("type", "object", "sections") and re.match(r"^[A-Za-z0-9_]{1,40}$", v)):
            return v
        return None
    if depth > 8:
        return None
    if isinstance(v, list):
        return [x for x in (_widget_clean(i, key, depth + 1) for i in v[:50]) if x is not None]
    if isinstance(v, dict):
        out = {}
        for k, x in v.items():
            k = str(k)
            if not (_FIELD_NAME.match(k) or k.isdigit()):
                continue
            got = _widget_clean(x, k, depth + 1)
            if got is not None:
                out[k] = got
        return out
    return None

PACKED_KINDS = ("items", "spells", "spellflags", "atlases", "itemsInstant")


def _unpack_rows(h):
    """A copy of the CTProbeDB.harvest table with each packed row decoded. CTProbe v18 keeps a harvested row as one string of JSON text (a table with
    fields, or a list); a v17 row is the table itself and stays as it is. A string that is no JSON row is dropped, so a bad row never reaches a file."""
    out = dict(h)
    for kind in PACKED_KINDS:
        t = h.get(kind)
        if isinstance(t, dict):
            pairs = t.items()
        elif isinstance(t, list):
            pairs = enumerate(t, 1)
        else:
            continue
        rows = {}
        for k, v in pairs:
            if isinstance(v, str):
                try:
                    v = json.loads(v)
                except ValueError:
                    continue
                if not isinstance(v, (dict, list)):
                    continue
            rows[str(k)] = v
        out[kind] = rows
    return out


def probe_harvest(sv_path):
    """(client, data, build) from the CTProbeDB.harvest that /ctp harvest saved (#373) and the CTProbeDB.measure.widgets that /ctp measure widgets saved,
    or None when the file has neither. data holds the kinds in HARVEST_KINDS, keyed by id (maps, spells, items, spellflags) or name (atlases); items may
    carry "instant" (the GetItemInfoInstant row of an id with no item info). Each entry keeps only the fields the fake client reads: game data that is
    the same for every player. A field a probe left in a table and the specs above do not name never reaches a file."""
    db = sv_json(sv_path).get("CTProbeDB")
    h = isinstance(db, dict) and db.get("harvest")
    widgets = db.get("measure", {}).get("widgets") if isinstance(db, dict) and isinstance(db.get("measure"), dict) else None
    if not isinstance(h, dict):
        h = {}
    h = _unpack_rows(h)
    if not h and not isinstance(widgets, dict):
        return None
    build = h.get("build") if isinstance(h.get("build"), list) else (widgets.get("build") if isinstance(widgets, dict) and isinstance(widgets.get("build"), list) else [])
    if isinstance(build, dict):
        build = [build[str(i)] for i in range(1, len(build) + 1) if str(i) in build]
    if len(build) < 4 or not isinstance(build[3], (int, float)):
        raise ValueError("%s has a CTProbeDB.harvest without the build, so the client is unknown" % sv_path)
    client = "forever" if build[3] >= 16000 else "era"
    def entries(t, keep):
        out = {}
        # keys 1..n read back as a list: its first entry is id 1
        for k, v in (t or {}).items() if isinstance(t, dict) else enumerate(t or [], 1):
            if isinstance(v, dict) and str(k).lstrip("-").isdigit():
                out[str(int(k))] = {f: v[f] for f in keep if f in v}
        return out
    atlases = {}
    for name, e in (h.get("atlases") or {}).items() if isinstance(h.get("atlases"), dict) else ():
        if isinstance(name, str) and _ATLAS_NAME.match(name):
            got = _shape(e, ATLAS_SPEC)
            if got:
                atlases[name] = got
    instant = {}
    for k, row in (_shape(h.get("itemsInstant"), ("map", {"n": "n", "v": ("map", "sn")})) or {}).items():
        instant[k] = row
    data = {"maps": entries(h.get("maps"), ("name", "mapType", "parent", "instance", "rect", "areaID", "flags", "group", "groupIndex")),
            "spells": entries(h.get("spells"), ("name", "icon")),
            "items": _shape(h.get("items"), ("map", ITEM_SPEC)) or {},
            "atlases": atlases,
            "spellflags": _shape(h.get("spellflags"), ("map", SPELLFLAG_SPEC)) or {},
            "traits": _shape(h.get("traits"), TRAITS_SPEC) or {},
            "itemclasses": _shape(h.get("itemclasses"), ITEMCLASS_SPEC) or {},
            "widgets": {k: v for k, v in (_widget_clean(widgets) or {}).items() if k not in ("build",)} if isinstance(widgets, dict) else {}}
    for row in data["maps"].values():
        if type(row.get("flags")) is not int or row["flags"] < 0:
            row.pop("flags", None)
    # the stats table of an item: upper-case names with numbers
    for k, e in (h.get("items") or {}).items() if isinstance(h.get("items"), dict) else ():
        stats = e.get("stats") if isinstance(e, dict) else None
        if isinstance(stats, dict) and str(k) in data["items"]:
            clean = {n: x for n, x in stats.items() if isinstance(n, str) and re.match(r"^[A-Z][A-Z0-9_]{0,63}$", n) and _is_num(x)}
            if clean:
                data["items"][str(k)]["stats"] = clean
    if instant:
        data["instant"] = instant
    school = _shape(h.get("schoolStrings"), ("map", "s"))
    if school:
        data["schoolStrings"] = school
    return client, data, str(build[0])


def write_harvest(sv_path, out):
    """Writes <out>/<client>-<kind>.json (maps, spells, items, atlases, spellflags, traits, itemclasses, widgets) from the CTProbe harvest; returns the paths written."""
    got = probe_harvest(sv_path)
    if not got:
        return []
    client, data, build = got
    written = []
    for kind in HARVEST_KINDS:
        if not data[kind] and not (kind == "items" and data.get("instant")):
            continue
        body = {kind: data[kind]}
        if kind == "items" and any(not ITEM_REV2.keys().isdisjoint(item) for item in data[kind].values()):
            body["rev"] = 2
        if kind == "items" and data.get("instant"):
            body["instant"] = data["instant"]
        if kind == "spellflags" and data.get("schoolStrings"):
            body["schoolStrings"] = data["schoolStrings"]
        path = os.path.join(out, "%s-%s.json" % (client, kind))
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            json.dump(dict({"format": 1, "client": client, "build": build}, **body), f, indent=0, sort_keys=True); f.write("\n")
        written.append((path, len(data[kind])))
    return written


SHAPE_ORDER = ("", "player", "target", "1", "0", "1,1")   # the first template that answered with a value is the one kept; slots and bags after these

PROBE_LUA = os.path.join(ROOT, "tools", "ctprobe", "CTProbe", "ProbeLists.lua")
SHAPE_TYPES = ("nil", "number", "string", "table", "function", "userdata", "thread", "true", "false")
SHAPE_MAX_N = 100
SHAPE_KEY = re.compile(r"^(player,)?slot:(\d+)$")

def probe_shape_names():
    """The fixed function list of CTProbe's /ctp shapes, read from ProbeLists.lua."""
    with open(PROBE_LUA, encoding="utf-8") as f:
        m = re.search(r"local SHAPE_NAMES = \[\[\n(.*?)\]\]", f.read(), re.S)
    return set(m.group(1).split()) if m else set()

def _shape_template_ok(key):
    if key in SHAPE_ORDER or key == "bag:0,1":
        return True
    m = SHAPE_KEY.match(key)
    return bool(m) and 1 <= int(m.group(2)) <= 19

def _shape_entry(where, v):
    """Check one saved template result: a bounded whole n and exactly n type names. Returns (n, types), or None for a call that raised."""
    if not isinstance(v, dict):
        raise ValueError("%s: not a table" % where)
    n = v.get("n")
    if n is None and v.get("err") is True:
        return None
    if isinstance(n, bool) or not isinstance(n, int) or not 0 <= n <= SHAPE_MAX_N:
        raise ValueError("%s: n must be a whole number from 0 to %d" % (where, SHAPE_MAX_N))
    t = v.get("t")
    if t is None:
        t = []
    if isinstance(t, dict):
        if set(t) != {str(i) for i in range(1, n + 1)}:
            raise ValueError("%s: the type list must hold exactly %d entries" % (where, n))
        t = [t[str(i)] for i in range(1, n + 1)]
    if not isinstance(t, list) or len(t) != n:
        raise ValueError("%s: the type list must hold exactly %d entries" % (where, n))
    for x in t:
        if not isinstance(x, str) or x not in SHAPE_TYPES:
            raise ValueError("%s: %r is not a Lua type name or true/false" % (where, x))
    return n, t

def probe_shapes(sv_path):
    """{client: {name: {"args": template, "n": count, "types": [...]}}} from the CTProbeDB.shapes that /ctp shapes saved. Only counts and Lua
    types are in the saved table, so nothing personal can be here. A function whose every call raised is left out; one that never
    returned a value is kept with n 0 and args "none". The client comes from the interface number of the build, as for harvests."""
    db = sv_json(sv_path).get("CTProbeDB")
    shapes = db.get("shapes") if isinstance(db, dict) else None
    if not isinstance(shapes, dict):
        return {}
    info = db.get("shapesInfo") if isinstance(db.get("shapesInfo"), dict) else {}
    out = {}
    for build, fns in shapes.items():
        toc = (info.get(build) or {}).get("toc")
        if not isinstance(toc, (int, float)) or not isinstance(fns, dict):
            raise ValueError("%s: the shapes of build %s have no interface number, so the client is unknown" % (sv_path, build))
        got = out.setdefault("forever" if toc >= 16000 else "era", {})
        names = probe_shape_names()
        for name, templates in fns.items():
            if name not in names:
                raise ValueError("%s: %r is not on CTProbe's list of functions" % (sv_path, name))
            if isinstance(templates, list) and not templates:
                templates = {}  # an empty Lua table reads back as an empty list: no call answered
            if not isinstance(templates, dict):
                raise ValueError("%s: %s has no table of results" % (sv_path, name))
            ok = {}
            for k, v in templates.items():
                if not _shape_template_ok(k):
                    raise ValueError("%s: %s has an unknown template %r" % (sv_path, name, k))
                e = _shape_entry("%s: %s[%s]" % (sv_path, name, k), v)
                if e:
                    ok[k] = {"n": e[0], "t": e[1]}
            if not ok:
                continue
            order = [k for k in SHAPE_ORDER if k in ok] + sorted(k for k in ok if k not in SHAPE_ORDER)
            pick = next((k for k in order if ok[k]["n"] > 0), None)
            if pick is None:
                got[name] = {"args": "none", "n": 0, "types": []}
                continue
            got[name] = {"args": pick, "n": ok[pick]["n"], "types": ok[pick]["t"]}
    return out

def cmd_shapes(a):
    try:
        found = probe_shapes(a.src)
    except (OSError, ValueError) as e:
        print("error: %s" % e, file=sys.stderr); return 2
    if not found:
        print("error: %s holds no CTProbeDB.shapes: run /ctp shapes in the game, then /reload" % a.src, file=sys.stderr); return 2
    path = a.out or os.path.join(ROOT, "tools", "clients", "measured-shapes.json")
    data = {"format": 1, "clients": {}}
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            old = json.load(f)
        if isinstance(old, dict) and isinstance(old.get("clients"), dict):
            data["clients"] = old["clients"]   # additive: a function this run did not measure keeps its entry
    for client, fns in found.items():
        have = data["clients"].setdefault(client, {})
        for name, new in fns.items():
            old = have.get(name)
            old_n = old.get("n") if isinstance(old, dict) else None
            if isinstance(old_n, int) and not isinstance(old_n, bool) and old_n > new["n"]:
                continue   # the richer measurement stays: a later run that saw less (or nothing) does not overwrite it
            have[name] = new
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=0, sort_keys=True); f.write("\n")
    print("shapes: %s -> %s" % (", ".join("%s %d functions" % (k, len(v)) for k, v in sorted(found.items())), path))
    return 0


# ---- ct values: what /ctp values saved (CTProbe v16) --------------------------------------------------------------------------------------
VALUES_FORMAT = 2
VALUE_MAX_RETURNS, VALUE_MAX_ENTRIES, VALUE_MAX_DEPTH = 40, 300, 3
VALUE_PLACEHOLDER = "Player-0-00000000"
VALUE_KEY = re.compile(r"^(?:[a-z_][A-Za-z0-9_]*|[A-Z][A-Z0-9_]*)$")
VALUE_PATH = re.compile(r"^(?:Interface|Fonts|Sound|Textures)[\\/][A-Za-z0-9_\-. \\/]*$")

def _probe_lua_text():
    with open(PROBE_LUA, encoding="utf-8") as f:
        return f.read()

def probe_value_names():
    """The fixed function list of CTProbe's /ctp values, read from ProbeLists.lua."""
    m = re.search(r"local VALUE_NAMES = \[\[\n(.*?)\]\]", _probe_lua_text(), re.S)
    return set(m.group(1).split()) if m else set()

def probe_value_tokens():
    """Argument tokens for /ctp values: unit tokens, small numbers, IDs and CVars from ProbeLists.lua, aura filters and GUID tokens."""
    text = _probe_lua_text()
    toks = {"HELPFUL", "HARMFUL"} | {str(i) for i in range(0, 41)}
    m = re.search(r"local VALUE_SPELLS, VALUE_ITEMS, VALUE_MAPS = \{([^}]*)\}, \{([^}]*)\}, \{([^}]*)\}", text)
    if m:
        for g in m.groups():
            toks |= {x.strip() for x in g.split(",") if x.strip()}
    m = re.search(r"local VALUE_CVARS = \{([^}]*)\}", text)
    if m:
        toks |= set(re.findall(r'"([^"]+)"', m.group(1)))
    m = re.search(r"local VALUE_UNITS = \{([^}]*)\}", text)
    units = re.findall(r'"([^"]+)"', m.group(1)) if m else []
    return toks | set(units) | {"guid:" + u for u in units}

VALUE_FORMATTER_NAMES = ("SecondsFormatterMixin.Format",)
# A formatter's text is checked by shape, never by trusting the record: numbers, each followed by a time unit word ("1 min 33 sec", "25h", "< 1 Hr").
_FORMATTER_UNIT = r"(?:s|m|h|d|y|secs?|seconds?|mins?|minutes?|hrs?|hours?|days?|yrs?|years?)"
VALUE_FORMATTER_TEXT = re.compile(r"^(?:[<>] ?)?\d{1,9}(?:\.\d{1,3})? ?%s\.?(?: \d{1,9}(?:\.\d{1,3})? ?%s\.?){0,5}$" % (_FORMATTER_UNIT, _FORMATTER_UNIT), re.IGNORECASE)

def _value_strings(v, pattern):
    """Every string in a saved value that matches the pattern."""
    if isinstance(v, str):
        return [v] if pattern.match(v) else []
    if isinstance(v, dict):
        return [s for x in v.values() for s in _value_strings(x, pattern)]
    if isinstance(v, list):
        return [s for x in v for s in _value_strings(x, pattern)]
    return []

def _value_template_ok(key, tokens):
    if key == "":
        return True
    parts = key.split(",")
    return len(parts) <= 3 and all(p in tokens or re.fullmatch(r"\d{1,7}", p) for p in parts)   # v17: the ids of a harvested map, area, game rule or channel

def _game_strings(client):
    """The strings the game itself writes for one client: the census's global string values and class names, the harvested map, spell and item names."""
    out = set()
    try:
        with open(os.path.join(ROOT, "tools", "clients", client + ".json"), encoding="utf-8") as f:
            c = json.load(f)
    except (OSError, ValueError):
        c = {}
    for v in (c.get("strings") or {}).values():
        if isinstance(v, str):
            out.add(v)
    fields = c.get("fields") or {}
    for g in ("LOCALIZED_CLASS_NAMES_MALE", "LOCALIZED_CLASS_NAMES_FEMALE"):
        if isinstance(fields.get(g), dict):
            out |= {v for v in fields[g].values() if isinstance(v, str)}
    for kind, key in (("maps", "maps"), ("spells", "spells"), ("items", "items")):
        try:
            with open(os.path.join(ROOT, "tools", "recordings", "%s-%s.json" % (client, kind)), encoding="utf-8") as f:
                rows = json.load(f).get(key) or {}
        except (OSError, ValueError):
            continue
        for row in rows.values():
            n = row.get("name") if isinstance(row, dict) else None
            if isinstance(n, str):
                out.add(n)
    return out

def _value_marker(v):
    return isinstance(v, dict) and set(v) == {"redacted", "len"} and v["redacted"] is True and isinstance(v["len"], int) \
        and not isinstance(v["len"], bool) and 0 <= v["len"] <= 100000

def _value_string(s, game, stats):
    """The string as it may be kept: unchanged when the game writes it (or it is an enum token, colour code, game path or the GUID placeholder), else redacted."""
    if len(s) <= 200 and (s == VALUE_PLACEHOLDER or re.fullmatch(r"[A-Z0-9_]+", s) or re.fullmatch(r"\|c[0-9A-Fa-f]{8}", s) or s == "|r"):
        return s
    if len(s) <= 260 and VALUE_PATH.match(s):
        return s
    if s in game:
        return s
    stats["redacted"] += 1
    return {"redacted": True, "len": len(s)}

def _value_check(where, v, depth, budget, game, stats):
    """Check one saved value and return it as JSON may hold it. A shape the probe never writes is a ValueError (the file is refused)."""
    if isinstance(v, bool):
        return v
    if isinstance(v, (int, float)):
        if v != v or v in (float("inf"), float("-inf")):
            raise ValueError("%s: a number that is not finite" % where)
        return v
    if isinstance(v, str):
        return _value_string(v, game, stats)
    if not isinstance(v, (dict, list)):
        raise ValueError("%s: not a number, boolean, string or table" % where)
    if _value_marker(v):
        return v
    if depth > VALUE_MAX_DEPTH:
        raise ValueError("%s: a table deeper than %d levels" % (where, VALUE_MAX_DEPTH))
    budget[0] -= len(v)
    if budget[0] < 0:
        raise ValueError("%s: more than %d entries" % (where, VALUE_MAX_ENTRIES))
    if isinstance(v, list):
        return [_value_check("%s[%d]" % (where, i + 1), x, depth + 1, budget, game, stats) for i, x in enumerate(v)]
    if v and all(isinstance(k, str) and k.isdigit() for k in v):   # a Lua array saved as keys "1" .. "n"
        if set(v) != {str(i) for i in range(1, len(v) + 1)}:
            raise ValueError("%s: an array with a gap" % where)
        return [_value_check("%s[%s]" % (where, i), v[str(i)], depth + 1, budget, game, stats) for i in range(1, len(v) + 1)]
    out = {}
    for k, x in v.items():
        if not isinstance(k, str) or not VALUE_KEY.match(k) or len(k) > 32:
            raise ValueError("%s: %r is not a field name" % (where, k))
        out[k] = _value_check("%s.%s" % (where, k), x, depth + 1, budget, game, stats)
    return out

def _value_entry(where, rec, game, stats):
    """(n, {position: value}) from one saved template result, or None for a call that raised."""
    if not isinstance(rec, dict):
        raise ValueError("%s: not a table" % where)
    if rec.get("n") is None and rec.get("err") is True:
        return None
    n = rec.get("n")
    if isinstance(n, bool) or not isinstance(n, int) or not 0 <= n <= VALUE_MAX_RETURNS:
        raise ValueError("%s: n must be a whole number from 0 to %d" % (where, VALUE_MAX_RETURNS))
    vals = rec.get("v")
    if vals is None:
        vals = {}
    if isinstance(vals, list):
        vals = {str(i + 1): x for i, x in enumerate(vals)}
    if not isinstance(vals, dict):
        raise ValueError("%s: v must be a table" % where)
    out = {}
    for k, x in vals.items():
        if not isinstance(k, str) or not k.isdigit() or not 1 <= int(k) <= n:
            raise ValueError("%s: position %r is outside the %d returns" % (where, k, n))
        out[k] = _value_check("%s[%s]" % (where, k), x, 1, [VALUE_MAX_ENTRIES], game, stats)
    return n, out

# Records that hold a name a player typed or another player's name: dropped whatever the text looks like (an all-capitals name passes the enum-token rule).
# Kept in step with VALUE_PEOPLE and PEOPLE_TABLE in CTProbe.lua.
VALUE_PEOPLE_POSITIONS = {
    "GetBattlefieldScore": (1,), "GetRaidRosterInfo": (1,), "GetGuildRosterInfo": (1,), "GetPlayerInfoByGUID": (5, 6),
    "C_LootHistory.GetPlayerInfo": (1,), "C_LootHistory.GetItem": (5,), "C_EquipmentSet.GetEquipmentSetInfo": (1,), "C_AddOns.GetAddOnInfo": (1, 2, 3),
}
VALUE_PEOPLE_TABLES = ("C_Traits.GetConfigInfo", "C_PvP.GetScoreInfo", "C_Map.GetMapGroupMembersInfo", "C_LootHistory.GetItem")
VALUE_PEOPLE_FIELDS = ("name", "realm", "guid", "fullName", "playerName", "ownerName", "winner", "owner")

def _strip_people(v):
    if isinstance(v, dict) and not _value_marker(v):
        return {k: _strip_people(x) for k, x in v.items() if k not in VALUE_PEOPLE_FIELDS}
    if isinstance(v, list):
        return [_strip_people(x) for x in v]
    return v

def _drop_people(name, entry):
    """(n, {position: value}) of a per-player reader without the names: the position becomes a redaction marker, a table loses its name fields."""
    if entry is None:
        return None
    n, vals = entry
    for pos in VALUE_PEOPLE_POSITIONS.get(name, ()):
        v = vals.get(str(pos))
        if isinstance(v, str):
            vals[str(pos)] = {"redacted": True, "len": len(v)}
    if name in VALUE_PEOPLE_TABLES:
        vals = {k: _strip_people(x) for k, x in vals.items()}
    return n, vals

def _value_build(build):
    if isinstance(build, str) and re.fullmatch(r"[0-9]+(?:[.][0-9]+){3}", build):
        return tuple(map(int, build.split(".")))
    return ()


def probe_values(sv_path):
    """({client: {"build": build, "functions": {name: {template: {"build": build, "n": n, "v": {position: value}}}}}}, redacted) from the CTProbeDB.values that /ctp values saved.
    Everything is checked again here: the function must be on CTProbe's fixed list, the template one of its argument lists, and the value a number,
    boolean, redaction marker or table of those, or a string the game writes (the client's census, maps, spells and items): any other string is redacted."""
    db = sv_json(sv_path).get("CTProbeDB")
    saved = db.get("values") if isinstance(db, dict) else None
    if not isinstance(saved, dict):
        return {}, 0
    info = db.get("valuesInfo") if isinstance(db.get("valuesInfo"), dict) else {}
    names, tokens = probe_value_names(), probe_value_tokens()
    out, stats = {}, {"redacted": 0}
    for build, fns in sorted(saved.items(), key=lambda item: _value_build(item[0])):
        if not _value_build(build):
            raise ValueError("invalid values build")
        toc = (info.get(build) or {}).get("toc")
        if not isinstance(toc, (int, float)) or isinstance(toc, bool) or not isinstance(fns, dict):
            raise ValueError("%s: the values of build %s have no interface number, so the client is unknown" % (sv_path, build))
        client = "forever" if toc >= 16000 else "era"
        game = _game_strings(client)
        out.setdefault(client, {"functions": {}})["build"] = str(build)   # the newest build of the client
        got = out[client]["functions"]
        for name, templates in fns.items():
            if name not in names:
                raise ValueError("%s: %r is not on CTProbe's list of functions" % (sv_path, name))
            if isinstance(templates, list) and not templates:
                templates = {}  # an empty Lua table reads back as an empty list: no call answered
            if not isinstance(templates, dict):
                raise ValueError("%s: %s has no table of results" % (sv_path, name))
            ok = {}
            for k, rec in templates.items():
                if not isinstance(k, str) or not _value_template_ok(k, tokens):
                    raise ValueError("%s: %s has an unknown template %r" % (sv_path, name, k))
                known = game
                if name in VALUE_FORMATTER_NAMES:   # v17: a formatter writes the game's own words with the numbers in them
                    known = game | set(_value_strings(rec, VALUE_FORMATTER_TEXT))
                e = _drop_people(name, _value_entry("%s: %s[%s]" % (sv_path, name, k), rec, known, stats))
                if e:
                    ok[k] = {"build": build, "n": e[0], "v": e[1]}
            if ok:
                got.setdefault(name, {}).update(ok)   # per template: a function another build measured keeps its other templates
    return out, stats["redacted"]

def merge_values(have, new):
    """Add the templates of new to have; where both hold a template the one with more returns stays (the newer build on a tie)."""
    for name, templates in new.items():
        mine = have.setdefault(name, {})
        for k, rec in templates.items():
            old = mine.get(k)
            if isinstance(old, dict) and isinstance(old.get("n"), int) and (
                    old["n"], _value_build(old.get("build"))) > (rec["n"], _value_build(rec.get("build"))):
                continue
            mine[k] = rec

def cmd_values(a):
    try:
        found, redacted = probe_values(a.src)
    except (OSError, ValueError) as e:
        print("error: %s" % e, file=sys.stderr); return 2
    if not found:
        print("error: %s holds no CTProbeDB.values: run /ctp values in the game, then /reload" % a.src, file=sys.stderr); return 2
    path = a.out or os.path.join(ROOT, "tools", "clients", "measured-values.json")
    data = {"format": VALUES_FORMAT, "clients": {}}
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            old = json.load(f)
        if isinstance(old, dict) and isinstance(old.get("clients"), dict):
            data["clients"] = old["clients"]   # additive: a function this run did not measure keeps its entry
    for client, rec in found.items():
        have = data["clients"].setdefault(client, {"functions": {}})
        have["build"] = max(rec["build"], have.get("build"), key=_value_build)
        merge_values(have.setdefault("functions", {}), rec["functions"])
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=0, sort_keys=True); f.write("\n")
    print("values: %s -> %s (%d strings redacted)" % (", ".join("%s %d functions" % (k, len(v["functions"])) for k, v in sorted(found.items())), path, redacted))
    return 0


# ---- #424: the gap readings CTProbe v19 saves in CTProbeDB.gaps[build][character][id] ------------------------------------------------
GAPS_MANIFEST = os.path.join(ROOT, "tools", "ctprobe", "gaps.json")
GAPS_FORMAT = 2
GAP_PRIVATE_KEYS = {"name", "realm", "guild", "guid", "fullName", "playerName", "ownerName", "sourceUnit", "battleTag", "money", "loadout", "configName"}
# CTProbe v20: gaps whose "name" fields are game text the probe already passed through G.text (spec, talent tab and talent names; skill line
# names), so the importer keeps them. Every other "name" is dropped as before (a bank tab name is typed by the player).
GAP_GAME_TEXT_NAMES = {"S3", "U12"}


def _item_fields_complete(rec):
    data = rec.get("v") if isinstance(rec, dict) else None
    return isinstance(data, dict) and data.get("complete") is True and isinstance(data.get("items"), (dict, list)) and bool(data["items"])


# Match G.DONE in CTProbe's Gaps.lua.
GAP_DONE = {
    "I6": _item_fields_complete,
    "I17": lambda r: isinstance(r, dict) and isinstance(r.get("v"), dict) and "open" in r["v"],
    "W13": lambda r: isinstance(r, dict) and isinstance(r.get("v"), dict) and r["v"].get("complete") is True,
}
GAP_TEXT_MAX = 400
GAP_GUID = re.compile(r"^([A-Za-z]+-)(.*)$")

def gap_manifest():
    with open(GAPS_MANIFEST, encoding="utf-8") as f:
        return json.load(f)

def _unpack_gap_row(s, keep):
    """Unpack one ns.packRow JSON string and pass its decoded value through _gap_value."""
    if not isinstance(s, str):
        return _gap_value(s, 0, keep)
    try:
        obj = json.loads(s)
    except ValueError:
        return _gap_value(s, 0, keep)
    return _gap_value(obj, 0, keep)

# Each reviewed refresh lists the builds it can retain for historical diagnostics.
FOREVER_REFRESH_BUILDS = {
    "1.60.1.71346": ("1.60.1.71309",),
    "1.60.1.71427": ("1.60.1.71309", "1.60.1.71346"),
    "1.60.1.71542": ("1.60.1.71309", "1.60.1.71346", "1.60.1.71427"),
    "1.60.1.71619": ("1.60.1.71309", "1.60.1.71346", "1.60.1.71427", "1.60.1.71542"),
}


def item_scope_matches(client, build, items):
    if not ((client == "era" and build == "1.15.9.71313")
            or (client == "forever" and build in FOREVER_REFRESH_BUILDS)):
        return True
    try:
        with open(os.path.join(ROOT, "tools", "recordings", client + "-items.json"), encoding="utf-8") as source:
            recorded = json.load(source)["items"]
    except (OSError, ValueError, KeyError, TypeError):
        return False
    return isinstance(recorded, dict) and items.keys() == recorded.keys()


def item_field_rows(items):
    """Validate packed I6 rows before they enter the bundle or the Lua decoder."""
    if isinstance(items, list):
        items = {str(i): row for i, row in enumerate(items, 1)}
    if not isinstance(items, dict):
        raise ValueError("invalid I6 item table")
    required = {"b", "l", "p", "r", "s", "x"}
    allowed = required | {"t"}
    for key, raw in items.items():
        try:
            row = json.loads(raw) if isinstance(raw, str) else raw
        except ValueError:
            raise ValueError("invalid I6 item row") from None
        if (not isinstance(key, str) or not re.fullmatch(r"[1-9][0-9]*", key)
                or not isinstance(row, dict) or not required <= row.keys() <= allowed
                or any(type(n) is not int or n < 0 for n in row.values())
                or not row["s"] or row["r"] not in (0, 1) or row.get("t") == 0):
            raise ValueError("invalid I6 item row")
        yield key, row


def _unpack_gap_reading(gid, rec, keep):
    """Sanitize one gap record, unpacking v21 ns.packRow strings in C1 (rows), C2 (chunks) and W13 (frames) before validation."""
    if not isinstance(rec, dict) or not isinstance(rec.get("v"), dict):
        return _gap_value(rec, 0, keep)
    v = rec["v"]
    if gid == "C1" and isinstance(v.get("rows"), list):
        out = {k: _gap_value(x, 1, keep) for k, x in v.items() if k != "rows" and (k not in GAP_PRIVATE_KEYS or k in keep)}
        out["rows"] = [_unpack_gap_row(r, keep) for r in v["rows"]]
        return {"v": out}
    if gid == "C2":
        out = {}
        for k, x in v.items():
            if k in GAP_PRIVATE_KEYS and k not in keep:
                continue
            if isinstance(x, dict) and isinstance(x.get("chunks"), list):
                entry = {ek: _gap_value(ev, 2, keep) for ek, ev in x.items() if ek != "chunks" and (ek not in GAP_PRIVATE_KEYS or ek in keep)}
                chunks = []
                for ch in x["chunks"]:
                    if isinstance(ch, str):
                        try:
                            arr = json.loads(ch)
                        except ValueError:
                            chunks.append(_gap_value(ch, 2, keep))
                            continue
                        if isinstance(arr, list):
                            chunks.append(json.dumps([_gap_value(el, 2, keep) for el in arr], separators=(",", ":")))
                        else:
                            chunks.append(_gap_value(arr, 2, keep))
                    else:
                        chunks.append(_gap_value(ch, 2, keep))
                entry["chunks"] = chunks
                out[k] = entry
            else:
                out[k] = _gap_value(x, 1, keep)
        return {"v": out}
    if gid == "W13" and isinstance(v.get("frames"), dict):
        out = {k: _gap_value(x, 1, keep) for k, x in v.items() if k != "frames" and (k not in GAP_PRIVATE_KEYS or k in keep)}
        out["frames"] = {fn: _unpack_gap_row(fv, keep) for fn, fv in v["frames"].items()}
        return {"v": out}
    clean = _gap_value(rec, 0, keep)
    if gid == "W6" and isinstance(v.get("ReputationFrame"), dict):
        # W6 has one code per provider row. Restore only this bounded layout
        # after normal text redaction, never a label or a faction name.
        boxes = v["ReputationFrame"].get("boxes")
        if isinstance(boxes, list) and len(boxes) == 1 and isinstance(boxes[0], dict):
            kinds = boxes[0].get("rowKinds")
            size = boxes[0].get("dataProviderSize")
            if (type(size) is int and isinstance(kinds, str) and GAP_TEXT_MAX < size <= 500
                    and len(kinds) == size and re.fullmatch("[HSE]+", kinds)):
                clean["v"]["ReputationFrame"]["boxes"][0]["rowKinds"] = kinds
    return clean

def _gap_value(v, depth=0, keep=frozenset()):
    """A saved reading checked again: private field names dropped (except the keys in keep), GUID-like and cast-id strings masked, long text
    redacted."""
    if depth > 8:
        return {"err": "depth"}
    if isinstance(v, dict):
        return {k: _gap_value(x, depth + 1, keep) for k, x in v.items() if k not in GAP_PRIVATE_KEYS or (k in keep and not isinstance(x, (dict, list)))}
    if isinstance(v, list):
        return [_gap_value(x, depth + 1, keep) for x in v]
    if isinstance(v, str):
        if len(v) > GAP_TEXT_MAX:
            return {"redacted": True, "len": len(v)}
        g = GAP_GUID.match(v)
        if g and re.match(r"^\d+-[0-9A-Fa-f-]+$", g.group(2)):   # a GUID or cast id: the type stays, every digit is masked
            return g.group(1) + re.sub(r"[0-9A-Fa-f]", "0", g.group(2))
    return v

def _gap_build(build):
    if not isinstance(build, str) or not re.fullmatch(r"[0-9]+(?:[.][0-9]+){3}", build):
        raise ValueError("invalid gap build")
    return tuple(map(int, build.split(".")))


# Unlike chat and target scenes, these variants must share a character profile.
PROFILE_SCENES = {"I3": ("repair",), "I7": ("BANKFRAME_OPENED",), "I18": ("BREATH",)}
PROFILE_EXTRAS = {("forever", "I3"): ("norepair",), ("era", "I7"): ("PLAYER_INTERACTION_MANAGER_FRAME_SHOW",)}


def _store_gap(rows, gid, key, reading):
    old = rows.get(key)
    if old is not None:
        if _gap_build(reading["sourceBuild"]) < _gap_build(old["sourceBuild"]):
            return
        if (gid == "U6" and key in ("selection-4", "selection-5")
                and old["sourceBuild"] == reading["sourceBuild"] and old["v"] != reading["v"]):
            raise ValueError("conflicting selection pair across imports")
        if gid == "W13" and GAP_DONE[gid](old) and not GAP_DONE[gid](reading):
            return  # Partial scans can fill holes but cannot replace a complete frame map.
        # Like the probe, keep independent scene observations for this profile and build.
        if ((gid in REQUIRED_SCENES or gid in PROFILE_SCENES)
                and reading["sourceBuild"] == old["sourceBuild"]
                and "err" not in old and "err" not in reading
                and isinstance(old.get("v"), dict) and isinstance(reading.get("v"), dict)
                and old["v"] and reading["v"]):
            reading = dict(reading, v={**old["v"], **reading["v"]})
    rows[key] = reading


def valid_frame_scan(scan, client, build, *, importing=False):
    frames = scan.get("frames")
    if not isinstance(frames, dict) or not frames:
        return False
    # Preserve older imports without totals. Calibration always requires a count.
    if not importing or "total" in scan:
        total = scan.get("total")
        # The old index-based Forever scan missed 22 names across reloads.
        legacy = client == "forever" and build == "1.60.1.71346" and total == 10732 and len(frames) == 10710
        if type(total) is not int or (total != len(frames) and not legacy):
            return False
    fields = {"parent", "root", "parentAnonymous", "parentErr"}
    for key, frame in frames.items():
        if not isinstance(key, str) or not key or not isinstance(frame, dict):
            return False
        outcomes = frame.keys() & fields
        if len(outcomes) != 1:
            return False
        outcome = outcomes.pop()
        if outcome == "parent":
            if not isinstance(frame["parent"], str) or not frame["parent"]:
                return False
        elif frame[outcome] is not True:
            return False
    return True


def probe_gaps(sv_path):
    """{client: {"build": build, "gaps": {id: {character: reading}}}} from CTProbeDB.gaps. Every key must be a gap of tools/ctprobe/gaps.json that
    the probe reads (category A, B or C on that client): any other key is an error, so the probe never writes what this importer does not read."""
    return probe_db_gaps(sv_json(sv_path).get("CTProbeDB"), sv_path)


def friendly_readings(samples, build):
    import verify_addon
    if not isinstance(samples, dict) or not isinstance(samples.get(build, {}), dict):
        raise ValueError("invalid friendly selection history")
    readings = {}
    for key, row in samples.get(build, {}).items():
        reading = {"sourceBuild": build, "v": {"friendly": _gap_value(row)}}
        if (not isinstance(key, str) or not re.fullmatch(r"[1-8]-[23]", key)
                or verify_addon.selection_gap({"pair": reading}, "forever", build)
                or row["isPlayer"] or row["reaction"]["v"] != [5]
                or "targetReaction" not in row or row["targetReaction"]["v"] != [int(key[0])]
                or row["selectionType"]["v"] != [int(key[2])]):
            raise ValueError("invalid friendly selection observation")
        readings[key] = reading
    return readings


def _selection_pair(db, bundle):
    """Build a separate U6 set from the explicit two-direction capture. Never infer a missing input."""
    import verify_addon
    build = bundle.get("build")
    history = db.get("selectionCalibration")
    pair = history.get(build) if isinstance(history, dict) else None
    if build != "1.60.1.71427" or not isinstance(pair, dict) or set(pair) != {"4", "5"}:
        raise ValueError("need a complete conflict-free Forever selection pair on 71427")
    rows = bundle["gaps"].setdefault("U6", {})
    fresh = {}
    for key, sample in pair.items():
        scene = _gap_value(sample)
        row = dict(sourceBuild=build, v={"friendly": scene})
        if (verify_addon.selection_gap({key: row}, "forever", build) or scene["isPlayer"]
                or scene["reaction"]["v"] != [5] or scene.get("targetReaction", {}).get("v") != [int(key)]):
            raise ValueError("invalid selection pair inputs")
        fresh["selection-" + key] = row
    diagnostics = friendly_readings(db.get("friendlySelection", {}), build)
    if verify_addon.selection_gap({**diagnostics, **fresh}, "forever", build):
        raise ValueError("conflicting selection diagnostics")
    _check_selection_rows(rows, fresh, build)
    rows.update(fresh)


def _check_selection_rows(rows, fresh, build):
    import verify_addon
    # A legacy row can retire only when all its recorded fields are reproduced.
    # Never assign it to either direction. Keep other scenes and fully observed rows.
    projections = [{k: v for k, v in r["v"]["friendly"].items() if k != "targetReaction"} for r in fresh.values()]
    for profile, row in list(rows.items()):
        if row["sourceBuild"] != build:
            continue
        scenes = row.get("v")
        if not isinstance(scenes, dict) or "friendly" not in scenes:
            continue
        scene = scenes["friendly"]
        if isinstance(scene, dict) and "targetReaction" not in scene:
            if scene not in projections or verify_addon.selection_gap({profile: row}, "forever", build):
                raise ValueError("unresolved legacy selection observation")
            del scenes["friendly"]
            if not scenes:
                del rows[profile]
    current = {k: r for k, r in rows.items() if r["sourceBuild"] == build}
    if verify_addon.selection_gap({**current, **fresh}, "forever", build):
        raise ValueError("conflicting selection observations")


def probe_db_gaps(db, sv_path, *, selection_pair=False):
    saved = db.get("gaps") if isinstance(db, dict) else None
    if not isinstance(saved, dict):
        return {}
    info = db.get("gapsInfo") if isinstance(db.get("gapsInfo"), dict) else {}
    by_id = {g["id"]: g for g in gap_manifest()["gaps"]}
    out = {}
    for build in sorted(saved, key=_gap_build):
        chars = saved[build]
        toc = (info.get(build) or {}).get("toc")
        if not isinstance(toc, (int, float)) or isinstance(toc, bool) or not isinstance(chars, dict):
            raise ValueError("%s: the gaps of build %s have no interface number, so the client is unknown" % (sv_path, build))
        client = toc_client(toc)
        if not client or int(toc) != toc:
            raise ValueError("%s: unsupported gap interface" % sv_path)
        got = out.setdefault(client, {"gaps": {}})
        got["build"] = str(build)
        for char, recs in chars.items():
            if not isinstance(char, str) or not re.match(r"^[A-Z_]+-[A-Za-z]+-\d+$", char):
                raise ValueError("%s: %r is not a character key (CLASS-Race-level)" % (sv_path, char))
            if isinstance(recs, list) and not recs:
                recs = {}
            for gid, rec in recs.items():
                g = by_id.get(gid)
                if not g or g["category"] not in ("A", "B", "C") or client not in g["clients"]:
                    raise ValueError("%s: the probe wrote %r, which tools/ctprobe/gaps.json does not list as a %s gap the probe reads" % (sv_path, gid, client))
                reading = _unpack_gap_reading(gid, rec, keep=frozenset({"name"}) if gid in GAP_GAME_TEXT_NAMES else frozenset())
                if not isinstance(reading, dict):
                    raise ValueError("invalid gap reading for " + gid)
                if gid == "W13" and GAP_DONE[gid](reading):
                    if not valid_frame_scan(reading["v"], client, build, importing=True):
                        raise ValueError("invalid completed W13 frame map")
                if gid == "I6":
                    if not _item_fields_complete(reading):
                        continue  # The probe resumes partial scans. Keep the last complete recording.
                    v = reading["v"]
                    v["items"] = {k: json.dumps(row, separators=(",", ":"), sort_keys=True)
                                  for k, row in item_field_rows(v["items"])}
                    if not item_scope_matches(client, build, v["items"]):
                        raise ValueError("I6 item IDs do not match the bundled recording for " + build)
                reading["sourceBuild"] = build
                _store_gap(got["gaps"].setdefault(gid, {}), gid, char, reading)
    if selection_pair:
        _selection_pair(db, out.get("forever", {}))
    return out


REQUIRED_SCENES = {"I13": ("options",), "C7": ("SAY",), "U6": ("dead", "friendly", "hostile", "neutralAttackable")}
FOREVER_SCENES = {"I13": ("quests", "empty"), "C7": ("CHANNEL", "SYSTEM", "YELL"), "U6": ("player", "tapped")}


def item_moves_complete(data, *, require_return):
    if not isinstance(data, dict):
        return False
    first, second = data.get("pickup1"), data.get("pickup2")
    if second is None and isinstance(first, list) and first == data.get("putdownSame") == data.get("putdownEmpty"):
        # Older probes could keep both movements in one burst after a same-slot unlock.
        locks = [(r.get("event"), r.get("args")) for r in first
                 if isinstance(r, dict) and r.get("event") in ("ITEM_LOCKED", "ITEM_UNLOCKED")]
        return ([event for event, _ in locks] == ["ITEM_LOCKED", "ITEM_UNLOCKED"] * 2
                and all(isinstance(args, list) and len(args) == 2 for _, args in locks)
                and locks[0][1] == locks[1][1] and locks[2][1] != locks[3][1])
    return bool(isinstance(first, list) and first and isinstance(second, list) and second
                and second == data.get("putdownEmpty")
                and (first == data.get("putdownSame") or not require_return and "putdownSame" not in data))


def missing_scenes(client, gid, rows):
    required = set(REQUIRED_SCENES[gid])
    if client == "forever":
        required.update(FOREVER_SCENES[gid])
    for row in rows:
        data = row.get("v")
        if isinstance(data, dict):
            required.difference_update(name for name, value in data.items() if isinstance(value, (dict, list)) and value)
    return sorted(required)


REFRESH_MAIN_FIELDS = {"U1": "stats", "S3": "specs", "S4": "treeIDs"}


def gap_readiness(found, client):
    """Lines saying what the client still needs: collected, by session step, the self-test plan's gaps, and those not on this client."""
    m = gap_manifest()
    bundle = found.get(client) or {}
    have, build = bundle.get("gaps", {}), bundle.get("build")
    refresh = client == "forever" and build in FOREVER_REFRESH_BUILDS
    scenes = []
    done, total, by_step, idle, plan = 0, 0, {}, [], []
    for g in m["gaps"]:
        if client not in g["clients"] or g["category"] not in ("A", "B", "C"):
            continue
        if g.get("source") == "plan:selftest":
            plan.append(g["id"]); continue
        total += 1
        chars = have.get(g["id"], {})
        field = REFRESH_MAIN_FIELDS.get(g["id"]) if refresh else None
        eligible = [r for c, r in chars.items() if r.get("sourceBuild", build) == build
                    and (g["category"] != "C" or field or c.endswith("-1"))]
        if field:
            eligible = [r for r in eligible if isinstance(r.get("v"), dict)
                        and isinstance(r["v"].get(field), (dict, list)) and r["v"][field]]
        if g["id"] == "I10":
            eligible = [r for r in eligible if item_moves_complete(r.get("v"), require_return=client == "forever")]
        if g["id"] in PROFILE_SCENES:
            fields = PROFILE_SCENES[g["id"]] + PROFILE_EXTRAS.get((client, g["id"]), ())
            eligible = [r for r in eligible if isinstance(r.get("v"), dict)
                        and all(isinstance(r["v"].get(f), dict) and r["v"][f] for f in fields)]
        if g["id"] in REQUIRED_SCENES:
            missing = missing_scenes(client, g["id"], eligible)
            if missing:
                scenes.append("%s: %s missing current scenes: %s" % (client, g["id"], " ".join(missing)))
                eligible = []
        if any(GAP_DONE.get(g["id"], lambda r: True)(r) for r in eligible):
            done += 1
        elif g.get("step"):
            by_step.setdefault(g["step"], []).append(g["id"])
        else:
            idle.append(g["id"])
    lines = ["%s: %d of %d gaps collected" % (client, done, total)]
    lines.extend(scenes)
    if idle:
        lines.append("%s: not read yet: %s" % (client, " ".join(idle)))
    for s in m["steps"]:
        if refresh and s["step"] == 12:
            actions = {}
            for gid in by_step.get(12, []):
                if gid == "C5":
                    action = "level 1 with default keys only, /ctp gaps bindings"
                elif gid in REFRESH_MAIN_FIELDS:
                    action = "main character, /ctp gaps " + ("nodes" if gid == "S4" else "character")
                else:
                    action = "level 1, /ctp gaps starter"
                actions.setdefault(action, []).append(gid)
            for action, ids in actions.items():
                lines.append(f"{client}: step 12, waiting for {' '.join(ids)}: {action}")
        elif s["step"] in by_step:
            lines.append("%s: step %d%s, waiting for %s: %s" % (client, s["step"], " (optional)" if s.get("optional") else "", " ".join(by_step[s["step"]]), s["text"]))
    if plan:
        lines.append("%s: the CheckThat self-test plan covers %s (ct verify reads its run)" % (client, " ".join(plan)))
    return lines

def offline_behavior(client, suite="behavior"):
    root = os.path.join(ROOT, "tools", "ctprobe")
    got = addon_tests(os.path.join(root, "CTProbe"), client, tests=os.path.join(root, suite))
    if len(got["results"]) != 1 or not got["results"][0]["ok"] or len(got["outputs"]) != 1:
        raise ValueError("offline behavior probe failed for " + client)
    return json.loads(next(iter(got["outputs"].values())))


def _timer_distance(timers, key):
    row = timers.get(key) if isinstance(timers, dict) else None
    if not isinstance(row, dict):
        return None
    first, second = row.get("frame1"), row.get("frame2")
    if (type(first) is int and type(second) is int and 0 <= first <= second
            and row.get("sameFrame") is (first == second)):
        return second - first


def timer_build(measure, interface):
    build = measure.get("build")
    parts = build.split() if isinstance(build, str) else []
    if len(parts) >= 6 and str(interface) == parts[5]:
        return ".".join(parts[:2])


def compare_behavior(trace, offline=None, *, measure=None):
    """Keep field regressions observable even when provenance blocks verification."""
    if not isinstance(trace, dict) or type(trace.get("interface")) is not int or not trace.get("build"):
        raise ValueError("missing behavior build or interface: run /ctp behavior with the current probe and /reload")
    client = toc_client(trace["interface"])
    if not client:
        raise ValueError("unsupported behavior interface")

    def complete(sample):
        return (isinstance(sample, dict) and sample.get("complete") is True
                and type(sample.get("interface")) is int and isinstance(sample.get("build"), str) and sample["build"]
                and type(sample.get("insertedText")) is bool
                and isinstance(sample.get("clickOrder"), list) and sample["clickOrder"]
                and isinstance(sample.get("editOrder"), list) and sample.get("dragAnchor"))

    if not complete(trace):
        raise ValueError("incomplete behavior reading")
    if offline is None:
        offline = offline_behavior(client)
    if not complete(offline):
        raise ValueError("incomplete offline behavior reading")
    provenance = [key for key in ("build", "interface") if trace[key] != offline[key]]
    differences = [key for key in ("clickOrder", "dragAnchor", "editOrder", "insertedText") if trace[key] != offline[key]]
    if measure is not None:
        # CTProbe keeps behavior across reloads but starts timers again at load.
        if timer_build(measure, offline["interface"]) != offline["build"]:
            provenance.append("timers.build")
    if measure is not None or "timers" in trace:
        timers = (measure if measure is not None else trace).get("timers")
        for key in ("afterInAfter", "afterInOnUpdate"):
            observed = _timer_distance(timers, key)
            simulated = _timer_distance(offline.get("timers"), key)
            if observed is None or simulated is None:
                (provenance if measure is not None else differences).append("timers." + key)
            elif observed != simulated:
                differences.append("timers." + key)
    return provenance, differences


def behavior_diff(trace, measure=None):
    provenance, differences = compare_behavior(trace, measure=measure)
    if provenance:
        raise ValueError("behavior build, interface or timer evidence incompatible: " + ", ".join(provenance))
    return differences


def table_key_diff(trace):
    if not isinstance(trace, dict) or type(trace.get("interface")) is not int:
        raise ValueError("missing table key interface")
    client = toc_client(trace["interface"])
    if not client:
        raise ValueError("unsupported table key interface")
    groups = ("plain", "control", "marked")
    operations = {state + op for state in ("absent", "present") for op in ("Read", "Write", "RawRead", "RawWrite")}

    def validate(row):
        if (not isinstance(row, dict) or type(row.get("revision")) is not int or row["revision"] != 1
                or row.get("complete") is not True or row.get("status") != "complete"
                or row.get("api") != ("settablesecurity" if client == "forever" else "SetTableSecurityOption")
                or not isinstance(row.get("build"), str) or not row["build"]
                or type(row.get("interface")) is not int
                or any(not isinstance(row.get(g), dict) or row[g].keys() != operations
                       or any(type(v) is not bool for v in row[g].values()) for g in groups)):
            raise ValueError("incomplete or incompatible table key reading")

    validate(trace)
    offline = offline_behavior(client, "table_keys")
    validate(offline)
    if any(trace[k] != offline[k] for k in ("build", "interface")):
        raise ValueError("table key build or interface differs from the offline client")
    return [g + "." + op for g in groups for op in sorted(operations) if trace[g][op] != offline[g][op]]


def freeze_write_diff(trace):
    operations = ("add", "replace", "delete", "rawAdd", "rawReplace", "metatable")
    flags = {op + suffix for op in operations for suffix in ("", "Changed")}

    def validate(row):
        if (not isinstance(row, dict) or type(row.get("revision")) is not int or row["revision"] != 1
                or row.get("status") != "complete" or type(row.get("interface")) is not int
                or not toc_client(row["interface"]) or not isinstance(row.get("build"), str) or not row["build"]
                or any(type(row.get(k)) is not bool for k in flags)):
            raise ValueError("incomplete or incompatible frozen write reading")

    validate(trace)
    offline = offline_behavior(toc_client(trace["interface"]), "freeze_writes")
    validate(offline)
    if any(trace[k] != offline[k] for k in ("build", "interface")):
        raise ValueError("frozen write build or interface differs from the offline client")
    return sorted(k for k in flags if trace[k] != offline[k])


def cmd_behavior(a):
    command = "tablekeys" if a.table_keys else "tablecheck" if a.freeze_writes else "behavior"
    try:
        db = sv_json(a.src)["CTProbeDB"]
        measure = db["measure"]
        if a.table_keys:
            trace = measure["tableKeys"]
            if any("event ADDON_ACTION_FORBIDDEN CTProbe " in line for line in db.get("log", [])):
                raise ValueError("forbidden CTProbe action in saved log, cannot trust table marking")
            differences = table_key_diff(trace)
            matched = "all 24 table key checks matched"
        elif a.freeze_writes:
            trace = measure["freezeWrites"]
            differences = freeze_write_diff(trace)
            matched = "all 12 frozen write checks matched"
        else:
            trace = measure["behavior"]
            differences = behavior_diff(trace, measure if "timers" in measure else None)
            matched = "all four behavior checks matched"
            if "timers" in measure:
                matched += " and both timer checks matched"
    except (OSError, ValueError, KeyError, TypeError) as e:
        print(f"error: cannot compare /ctp {command}:", e, file=sys.stderr)
        return 2
    print("%s %s: %s" % (toc_client(trace["interface"]), trace["build"],
                          "different " + ", ".join(differences) if differences else matched))
    return int(bool(differences))


def cmd_gaps(a):
    try:
        if getattr(a, "selection_pair", False):
            found = probe_db_gaps(sv_json(a.src).get("CTProbeDB"), a.src, selection_pair=True)
        else:
            found = probe_gaps(a.src)
    except (OSError, ValueError) as e:
        print("error: %s" % e, file=sys.stderr); return 2
    if not found:
        print("error: %s holds no CTProbeDB.gaps: check the saved file and client" % a.src, file=sys.stderr); return 2
    path = a.out or os.path.join(ROOT, "tools", "clients", "measured-gaps.json")
    if getattr(a, "preview", False):
        import verify_addon
        try:
            merged = _merged_gaps(path, found)
            builds, _ = verify_addon.calibration_sources(diagnose=True, gap_data=merged, clients=sorted(found))
            incomplete = False
            for client, sources in builds.items():
                for line in gap_readiness(merged["clients"], client):
                    print(line)
                incoming = found[client]["build"]
                current = incoming == sources["census"] == sources["gaps"]
                incomplete |= not current
                print(f"{client}: source {incoming}, census {sources['census']}, merged gaps {sources['gaps']}, replay pending")
            return int(incomplete)
        except (OSError, ValueError, TypeError, KeyError, AttributeError) as e:
            print("error: cannot preview gap readings: %s" % e, file=sys.stderr)
            return 2
    for client in sorted(found):
        for line in gap_readiness(found, client):
            print(line)
    if a.check:
        return 0
    try:
        _merge_gaps(path, found)
    except (OSError, ValueError, TypeError, KeyError, AttributeError) as e:
        print("error: cannot merge gap readings: %s" % e, file=sys.stderr)
        return 2
    print("gaps: %s -> %s" % (", ".join("%s %d gaps" % (k, len(v["gaps"])) for k, v in sorted(found.items())), path))
    return 0


def check_gap_origins(data):
    if data.get("format") == GAPS_FORMAT:
        for bundle in data["clients"].values():
            for rows in bundle["gaps"].values():
                for reading in rows.values():
                    _gap_build(reading.get("sourceBuild"))


def _merged_gaps(path, found):
    data = {"format": GAPS_FORMAT, "clients": {}}
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            old = json.load(f)
        if not isinstance(old, dict) or old.get("format") not in (1, GAPS_FORMAT) or not isinstance(old.get("clients"), dict):
            raise ValueError("unsupported gap bundle")
        check_gap_origins(old)
        data.update(old, format=GAPS_FORMAT)
    # The format applies to both clients even when this import updates only one.
    for bundle in data["clients"].values():
        for chars in bundle["gaps"].values():
            for reading in chars.values():
                reading.setdefault("sourceBuild", bundle["build"])
    for client, rec in found.items():
        have = data["clients"].setdefault(client, {"gaps": {}, "build": rec["build"]})
        have["build"] = max(have["build"], rec["build"], key=_gap_build)
        for gid, chars in rec["gaps"].items():
            rows = have["gaps"].setdefault(gid, {})
            if gid == "U6" and {"selection-4", "selection-5"} <= chars.keys():
                pair = {key: chars[key] for key in ("selection-4", "selection-5")}
                _check_selection_rows(rows, pair, rec["build"])
            for key, reading in chars.items():
                _store_gap(rows, gid, key, reading)
    return data


def _merge_gaps(path, found):
    data = _merged_gaps(path, found)
    folder = os.path.dirname(os.path.abspath(path))
    os.makedirs(folder, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", dir=folder, encoding="utf-8", newline="\n", delete=False) as tmp:
        try:
            json.dump(data, tmp, indent=0, sort_keys=True)
            tmp.write("\n")
            tmp.close()
            os.replace(tmp.name, path)
        finally:
            if os.path.exists(tmp.name):
                os.unlink(tmp.name)


def cmd_recordings(a):
    if getattr(a, "suggest", None):
        return cmd_suggest(a)
    if not a.src:
        print("error: recordings needs --src (the CTProbe.lua file) or --suggest FOLDER", file=sys.stderr); return 2
    harvested = None
    try:
        harvested = probe_harvest(a.src)
    except (OSError, ValueError) as e:
        print("error: %s" % e, file=sys.stderr); return 2
    if harvested and not a.contribute:   # #373: game data from /ctp harvest, beside the recorded calls
        if not a.out and not os.path.exists(os.path.join(ROOT, ".git")):   # an installed copy: an update replaces its folder
            print("error: these tools are an installed copy, which an update replaces: pass -o with a folder in your addon's repository "
                  "(for example -o MyAddon/recordings) and name it in the plan's offline.recordings", file=sys.stderr)
            return 2
        out = a.out or os.path.join(ROOT, "tools", "recordings")
        os.makedirs(out, exist_ok=True)
        for path, n in write_harvest(a.src, out):
            print("recordings: %d entries -> %s" % (n, path))
        db = sv_json(a.src).get("CTProbeDB") or {}
        if not isinstance(db.get("fixtures"), dict):
            return 0
    if not a.out and not a.contribute and not os.path.exists(os.path.join(ROOT, ".git")):   # an installed copy: an update replaces it, recordings and all
        print("error: these tools are an installed copy, which an update replaces: pass -o with a folder in your addon's repository "
              "(for example -o MyAddon/recordings) and name it in the plan's offline.recordings", file=sys.stderr)
        return 2
    try:
        client, rec, skipped = probe_recordings(a.src)
    except (OSError, ValueError) as e:
        print("error: %s" % e, file=sys.stderr); return 2
    if a.contribute:   # a review of what this run offers the bundled recordings: nothing is written
        return cmd_contribute(client, rec, skipped)
    out = a.out or os.path.join(ROOT, "tools", "recordings")
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, client + ".json")
    old = {}
    if os.path.isfile(path):
        with open(path, encoding="utf-8") as f:
            old = (json.load(f).get("calls") or {})
    def scene_of(label, call):
        m = re.match(r"^([a-z]+):", label)
        return (call.get("window"), m.group(1) if m else "")
    recorded = {scene_of(label, call) for label, call in rec["calls"].items() if call.get("window")}
    replaced = sorted(label for label, call in old.items() if label not in rec["calls"] and call.get("source") and call.get("window")
                      and scene_of(label, call) in recorded)   # an authored row of a scene the run recorded is not the game's: it goes
    for label in replaced:
        del old[label]
    dropped = sorted(set(old) - set(rec["calls"]))
    sigs, structures = load_signatures(True)
    differs = [(label, p) for label, call in sorted(rec["calls"].items()) for p in signature_problems(client, label, call, sigs, structures)]
    confirmed, changed = [], []
    for label, call in sorted(rec["calls"].items()):
        was = old.get(label)
        if not (was and was.get("source")):
            continue
        same = (was.get("n"), sorted(was.get("nils") or []), [_rtype(v) for v in was.get("returns") or []]) == \
               (call.get("n"), sorted(call.get("nils") or []), [_rtype(v) for v in call.get("returns") or []])
        (confirmed if same else changed).append((label, was["source"].get("kind")))
    if a.merge:
        for label in dropped:
            rec["calls"][label] = old[label]
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(rec, f, indent=1, sort_keys=True); f.write("\n")
    print("recordings: %d calls for %s (build %s) -> %s" % (len(rec["calls"]), client, rec["build"], path))
    for label, why in skipped:
        print("  left out  %s: %s" % (label, why))
    for label in replaced:
        print("  replaced %s: the run recorded its scene, so the %s entry goes" % (label, "derived"))
    for label, kind in confirmed:
        print("  confirmed %s: the game agrees with the %s entry in shape; the game's values replace it" % (label, kind))
    for label, kind in changed:
        print("  changed  %s: the game differs from the %s entry in count, nils or types; check the signature" % (label, kind))
    for label, why in differs:
        print("  differs from signature  %s: %s" % (label, why))
    for label in dropped:
        print(("  kept     %s: in the old file, not in this run (--merge)" if a.merge else "  dropped  %s: in the old file, not in this run; --merge keeps it") % label)
    return 0


WATCH = ("CheckThat", "KeepThat", "DontDoThat", "ClosestVendor")   # the files collected when no plan is given

def sv_wanted(plan):
    """(file names, globals) a plan asks for: its addon's file, CheckThat's own, and every logs.*.global."""
    plan = plan if isinstance(plan, dict) else {}
    stems = ["CheckThat"] + ([plan["addon"]] if isinstance(plan.get("addon"), str) else [])
    logs = plan.get("logs") if isinstance(plan.get("logs"), dict) else {}
    globs = {l["global"] for l in logs.values() if isinstance(l, dict) and isinstance(l.get("global"), str)}
    return tuple(stems), globs

def find_sv(src, stems=WATCH, globs=(), defined=None):
    """Saved-variables files under src: those named in stems, and (when globs is given) those that assign one of the globals.
    Each global found is added to the set defined."""
    found = set()
    for p in glob.glob(os.path.join(src, "**", "SavedVariables", "*.lua"), recursive=True):
        hit = os.path.basename(p)[:-4] in stems
        if globs:
            try:
                with open(p, "rb") as fh:
                    data = fh.read()
            except OSError:
                continue
            for g in globs:
                if re.search(rb"(?m)^\s*" + re.escape(g.encode()) + rb"\s*=", data):
                    hit = True
                    if defined is not None:
                        defined.add(g)
        if hit:
            found.add(p)
    return sorted(found)


WOW_CLIENTS = ("_classic_era_", "_forever_")


def wow_sources(wow):
    """Standard layout: <game dir>/<client>/WTF and <client>/Screenshots for each client folder that exists."""
    found = [c for c in WOW_CLIENTS if os.path.isdir(os.path.join(wow, c, "WTF"))]
    return [(os.path.join(wow, c, "WTF"), wow) for c in found], [os.path.join(wow, c, "Screenshots") for c in found]


def find_wow():
    """The game folder in a usual install place for this OS, or None. It holds _classic_era_ or _forever_ with a WTF folder."""
    pf = [os.environ.get(k) for k in ("ProgramFiles(x86)", "ProgramFiles")]
    drives = ["C:/Program Files (x86)", "C:/Program Files", "D:/Program Files (x86)", "D:/Program Files"] if os.name == "nt" else []
    wine = ["~/.wine/drive_c/Program Files (x86)", "~/Games/world-of-warcraft/drive_c/Program Files (x86)"] if sys.platform.startswith("linux") else []
    bases = [p for p in pf + drives] + [os.path.expanduser(p) for p in wine] + (["/Applications"] if sys.platform == "darwin" else [])
    for base in bases:
        w = os.path.join(base, "World of Warcraft") if base else None
        if w and wow_sources(w)[0]:
            return w
    return None

def cmd_collect(a):
    dest = a.dest
    try:
        load_refused(dest)
    except ValueError as exc:
        print("error:", exc, file=sys.stderr)
        return 1
    wow = getattr(a, "wow", None)
    if not a.src and not wow and not os.path.isdir(default_src()):
        wow = find_wow()
        if not wow:
            sys.exit("no saved variables found: pass --wow <game folder> (holds _classic_era_ or _forever_), or --src <WTF folder>; CT_WOW and CT_WTF work too (docs/harvesting.md)")
        print("using the game folder %s" % wow)
    if a.src or not wow:
        sources, shot_dirs = [(a.src or default_src(), a.src or default_src())], [getattr(a, "shots", None)]
    else:
        sources, shot_dirs = wow_sources(wow)
        if not sources:
            sys.exit("no %s folder with WTF under %s" % (" or ".join(WOW_CLIENTS), wow))
        if getattr(a, "shots", None):
            shot_dirs = [a.shots]
    new_sv = new_runs = failed = 0
    plan = getattr(a, "plan", None)
    want = sv_wanted(load_yaml(plan)) if plan else (WATCH, set())
    defined = set()
    for src, base in sources:
        n_sv, n_runs, n_failed = collect_src(src, base, dest, want, defined)
        new_sv += n_sv; new_runs += n_runs; failed += n_failed
    for g in sorted(want[1] - defined):
        print("warning: no saved-variables file under %s defines %s (a plan log reads it)" % (", ".join(s for s, _ in sources), g), file=sys.stderr)
    new_shots, loose = 0, []
    for d in shot_dirs:
        n, un = collect_shots(dest, d, all_shots=getattr(a, "all_shots", False), slack=getattr(a, "shot_slack", 2))
        new_shots += n; loose += un
    print("collected: %d new saved-variable copies, %d new run revisions, %d new screenshots -> %s" % (new_sv, new_runs, new_shots, dest))
    if loose:
        print("%d screenshot%s matched no attempt (taken outside every step, within an hour of one)%s" % (
            len(loose), "" if len(loose) == 1 else "s", "" if getattr(a, "verbose", False) else ": --verbose names them, --all-shots keeps them"))
        near = min(g for _, _, _, g in loose)
        if near <= SHOT_SKEW_HINT:
            print("the nearest is %d s outside a step: on a game folder over a network mount the file times may differ from the game clock; try --shot-slack %d" % (near, near + 1))
        if getattr(a, "verbose", False):
            for name, rid, sid, gap in loose:
                print("  %s: %d s from step %s of run %s" % (name, gap, sid, rid))
    if failed:
        print("error: %d saved-variables file(s) could not be decoded (is the file damaged?)" % failed, file=sys.stderr)
        return 1
    return 0


def default_src():
    return os.path.join(os.path.dirname(ROOT), "shared-addon-resources", "saved")


def installed_version_lines(client_dir, root=ROOT):
    """#253: the ## Version: of the CheckThat installed in this client folder against this checkout's. A second checkout can overwrite
    the installed addon, and a plan then runs against the wrong version. A missing install is a note, not an error."""
    mine = toc_version_raw(os.path.join(root, "CheckThat", "CheckThat_Vanilla.toc"))
    folder = os.path.join(client_dir, "Interface", "AddOns", "CheckThat")
    tocs = sorted(glob.glob(os.path.join(folder, "CheckThat_*.toc")))
    if not tocs:
        return ["  installed CheckThat: none in %s" % folder]
    toc = next((t for t in tocs if t.endswith("_Vanilla.toc")), tocs[0])
    have = toc_version_raw(toc)
    if not have:
        return ["  installed CheckThat: no ## Version: in %s" % toc]
    if not mine or have == mine:
        return ["  installed CheckThat %s%s" % (have, ", the same as this checkout" if mine else "")]
    return ["  warning: installed CheckThat %s, checkout %s: copy this checkout's CheckThat folder to %s before a run" % (have, mine, folder)]

def doctor_report(src=None, wow=None, env=None, want=(WATCH, ())):
    """Lines that say where collect looks, what it finds there and the likely reason for a miss. Returns (lines, found): found is the
    number of saved-variables files collect would read. want is (file names, globals), as collect --plan gives. It reads nothing but
    folder listings and file times; a folder it cannot read is reported, not raised."""
    env = os.environ if env is None else env
    src, wow = src or env.get("CT_WTF"), wow or env.get("CT_WOW")
    lines, found = [], 0
    def report_src(label, folder, base):
        nonlocal found
        lines.append("%s: %s" % (label, folder))
        try:
            files = find_sv(folder, want[0], want[1])
        except OSError as e:
            lines.append("  cannot read it: %s" % e)
            return
        if not os.path.isdir(folder):
            lines.append("  not a folder: check the path (a typo, a drive that is not mounted, or a Wine prefix on another path)")
            return
        if not files:
            lines.append("  no saved-variables file named %s under it: the addon writes one only after /reload or logout, and only for a character that logged in" % ", ".join(want[0]))
        for f in files:
            try:
                mt = os.path.getmtime(f)
            except OSError as e:
                lines.append("  cannot read %s: %s" % (f, e))
                continue
            lines.append("  found %s, modified %s, %s ago" % (os.path.relpath(f, base), time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(mt)), age(time.time() - mt)))
            found += 1
    if src:
        lines.append("--src or CT_WTF is set: it wins over the game folder")
        report_src("WTF folder", src, src)
    else:
        if wow:
            lines.append("game folder from --wow or CT_WOW: %s" % wow)
        elif os.path.isdir(default_src()):
            lines.append("default folder %s exists, so collect reads it as a WTF folder" % default_src())
            report_src("WTF folder", default_src(), default_src())
            return lines, found
        else:
            wow = find_wow()
            lines.append("no --src, --wow, CT_WTF or CT_WOW, and no default folder: %s" % (("found a game folder in a usual place: %s" % wow) if wow else "no game folder in a usual install place for this OS"))
        if not wow:
            lines.append("  pass --wow <game folder> (it holds _classic_era_ or _forever_) or --src <WTF folder>, or set CT_WOW or CT_WTF in .ct.env (docs/harvesting.md)")
        elif not os.path.isdir(wow):
            lines.append("  %s is not a folder: check the path, a mounted drive or a Wine prefix" % wow)
        else:
            for c in WOW_CLIENTS:
                wtf = os.path.join(wow, c, "WTF")
                if os.path.isdir(wtf):
                    report_src(c, wtf, wow)
                    lines.extend(installed_version_lines(os.path.join(wow, c)))
                    shots = os.path.join(wow, c, "Screenshots")
                    try:
                        lines.append("  screenshots: %s" % (("%d file(s) in %s" % (len(os.listdir(shots)), shots)) if os.path.isdir(shots) else "no Screenshots folder (collect skips it)"))
                    except OSError as e:
                        lines.append("  screenshots: cannot read %s: %s" % (shots, e))
                else:
                    lines.append("%s: no WTF folder at %s (this client is not installed or never started here)" % (c, wtf))
            try:
                others = sorted(d for d in os.listdir(wow) if d.startswith("_") and d.endswith("_") and d not in WOW_CLIENTS and os.path.isdir(os.path.join(wow, d, "WTF")))
            except OSError as e:
                others = []
                lines.append("cannot list %s: %s" % (wow, e))
            for d in others:
                lines.append("%s: has a WTF folder, but collect does not read it (only %s are measured layouts); pass --src %s to read it" % (d, " and ".join(WOW_CLIENTS), os.path.join(wow, d, "WTF")))
    if not found:
        lines.append("result: collect would find nothing")
    else:
        lines.append("result: collect would read %d saved-variables file(s)" % found)
    return lines, found


def tools_ready(which=shutil.which, find_spec=importlib.util.find_spec):
    """True when Python has PyYAML and jsonschema and LuaJIT is on the PATH."""
    return all(find_spec(m) is not None for m in ("yaml", "jsonschema")) and bool(which("luajit"))

def compare_skills(directory):
    """Compare guidance only. A plugin renames the skills in Markdown during packaging."""
    from pathlib import Path
    reference = Path(ROOT) / "skills"
    if not reference.is_dir():
        reference = Path(ROOT).parent.parent  # installed <skills>/<plan>/ct
    target = Path(directory)
    def names(root):
        if not (root / "ct-test-plan").exists() and (root / "plan").is_dir():
            return ("plan", "verify", "write-tests")
        return ("ct-test-plan", "ct-verify", "ct-write-tests")
    source_names, target_names = names(reference), names(target)
    def files(root, folders):
        result = {}
        for i, folder in enumerate(folders):
            if i == 2 and not (root / folder).is_dir():
                continue  # an install from before this skill: its files are listed as missing
            for p in (root / folder).iterdir():
                if p.suffix not in (".md", ".yaml") or not p.is_file():
                    continue
                text = p.read_text(encoding="utf-8")
                if source_names != target_names and p.suffix == ".md":
                    text = text.replace("ct-test-plan", "plan").replace("ct-verify", "verify")
                    if i == 2:  # as in the Makefile: only this skill's own pages use its short name
                        text = text.replace("ct-write-tests", "write-tests")
                result[(i, p.name)] = hashlib.sha256(text.encode()).digest()
        return result
    expected, found = files(reference, source_names), files(target, target_names)
    for i, folder in enumerate(source_names):
        if (i, "SKILL.md") not in expected:
            raise ValueError("missing reference guide in %s" % (reference / folder))
    changed = []
    for key in sorted(expected.keys() | found.keys()):
        if expected.get(key) != found.get(key):
            status = "missing" if key not in found else "extra" if key not in expected else "different"
            changed.append("%s/%s (%s)" % (target_names[key[0]], key[1], status))
    return changed


def cmd_doctor(a):
    changed = []
    if getattr(a, "compare_skills", None) is not None:
        if not a.tools or not a.compare_skills.strip():
            print("doctor --compare-skills needs --tools and a skills directory", file=sys.stderr)
            return 2
        try:
            changed = compare_skills(a.compare_skills)
        except (OSError, ValueError) as e:
            print("Cannot compare skill guidance: %s" % e, file=sys.stderr)
            return 2
        print("Skill guidance differs:" if changed else "Skill guidance matches.")
        for entry in changed:
            print("  " + entry)
    if getattr(a, "tools", False):   # the tools section alone: saved variables play no part in the answer
        print("\n".join(tools_lines()))
        return 0 if tools_ready() and not changed else 1
    plan = getattr(a, "plan", None)
    lines, found = doctor_report(getattr(a, "src", None), getattr(a, "wow", None), want=sv_wanted(load_yaml(plan)) if plan else (WATCH, ()))
    print("\n".join(lines + [""] + tools_lines()))
    return 0 if found else 1   # the tools section never changes the exit code: it stays the saved-variables answer


CENSUS_MISSING = "no census in the saved variables. Run /ct census, wait for completion, type /reload, then copy SavedVariables again."

def census_manifest(rec):
    """The manifest dict (docs/harvesting.md) for one census record of CheckThatDB.global.census, or None when it is not one.
    The game recorded only the names it defines itself. When the client could not tell (the record says "unfiltered"), globals
    that a loaded addon owns (names that start with its folder name) are dropped as the best guess."""
    if not isinstance(rec, dict) or not isinstance(rec.get("globals"), dict) or not isinstance(rec.get("interface"), (int, float)):
        return None
    addons = [x for x in (rec.get("addons") if isinstance(rec.get("addons"), list) else []) if isinstance(x, str) and len(x) > 2 and not x.startswith("Blizzard_")]
    own = (lambda name: any(name.startswith(x) for x in addons)) if rec.get("unfiltered") else (lambda name: False)
    def dict_of(v):   # an empty Lua table decodes to a list
        return v if isinstance(v, dict) else {}
    interface = int(rec["interface"])
    return {"format": 1, "client": "forever" if interface >= 16000 else "era", "build": str(rec.get("build")), "interface": interface,
            "date": rec.get("date"), "addons": sorted(addons),
            "globals": {k: v for k, v in rec["globals"].items() if not own(k)},
            "insecure": {k: v for k, v in dict_of(rec.get("insecure")).items() if isinstance(v, str)},
            "tables": {k: dict_of(v) for k, v in dict_of(rec.get("tables")).items() if not own(k)},
            "widgets": {k: sorted(v) for k, v in dict_of(rec.get("widgets")).items() if isinstance(v, list)},
            "unavailable": sorted(rec["unavailable"]) if isinstance(rec.get("unavailable"), list) else [],
            "truncated": sorted(x for x in rec["truncated"] if isinstance(x, str)) if isinstance(rec.get("truncated"), list) else [],
            **({"unfiltered": True} if rec.get("unfiltered") else {}), **census_rev2(rec, own)}

CENSUS_SEP, CENSUS_END = "\x1f", "\x1e"   # Census.SEP and Census.END: a packed list is "name" SEP "value" END for each entry

def census_unpack(chunks):
    """{name: value} from a packed census list (strings, templates): a list of saved strings."""
    out = {}
    for c in chunks if isinstance(chunks, list) else []:
        if not isinstance(c, str):
            continue
        for entry in c.split(CENSUS_END):
            if CENSUS_SEP in entry:
                name, value = entry.split(CENSUS_SEP, 1)
                out[name] = value
    return out

def census_frame(text):
    """{kind, protected?, keys?} from one saved frame entry: "<kind>[,protected][;key,key...]", or "forbidden"."""
    if not isinstance(text, str):
        return None
    if text == "forbidden":
        return {"forbidden": True}
    head, _, keys = text.partition(";")
    kind, _, flag = head.partition(",")
    f = {"kind": kind}
    if flag == "protected":
        f["protected"] = True
    if keys:
        f["keys"] = keys.split(",")
    return f

def census_rev2(rec, own):
    """The rev 2 keys of a census record (Census.lua), decoded, for the manifest. Empty for an older record."""
    if not isinstance(rec.get("rev"), (int, float)) or rec["rev"] < 2:
        return {}
    def dict_of(v):
        return v if isinstance(v, dict) else {}
    scalar = lambda v: isinstance(v, (int, float, bool, str))
    def maps(v, ok):   # {table or path: {key: value}}, the keys and values of each kept as they are
        return {k: {kk: vv for kk, vv in dict_of(m).items() if ok(vv)} for k, m in dict_of(v).items() if not own(k.split(".")[0])}
    frames = {k: census_frame(v) for k, v in dict_of(rec.get("frames")).items() if not own(k)}
    for k, t in census_rev4(rec).get("objTypes", {}).items():   # rev 4 (#393): the metatable's type, on the frame entry
        if isinstance(frames.get(k), dict) and "kind" in frames[k]:
            frames[k]["objType"] = t
    return {"rev": 2, "locale": rec.get("locale"),
            "values": {k: v for k, v in dict_of(rec.get("values")).items() if isinstance(v, (int, float, bool)) and not own(k)},
            "strings": {k: v for k, v in census_unpack(rec.get("strings")).items() if not own(k)},
            "enums": maps(rec.get("enums"), lambda v: isinstance(v, (int, float))),
            "keyed": maps(rec.get("keyed"), lambda v: isinstance(v, str)),
            "fields": maps(rec.get("fields"), scalar),
            "nested": maps(rec.get("nested"), lambda v: isinstance(v, str)),
            "insecureMembers": {k: v for k, v in dict_of(rec.get("insecureMembers")).items() if isinstance(v, str)},
            "proxies": sorted(x for x in rec.get("proxies") or [] if isinstance(x, str)) if isinstance(rec.get("proxies"), list) else [],
            "frames": {k: v for k, v in frames.items() if v},
            "scripts": {k: list(v) for k, v in dict_of(rec.get("scripts")).items() if isinstance(v, list)},
            "templates": census_unpack(rec.get("templates")),
            "skipped": sorted(x for x in rec.get("skipped") or [] if isinstance(x, str)) if isinstance(rec.get("skipped"), list) else [],
            **census_rev3(rec), **({"rev": 4} if census_rev4(rec) else {})}

def census_rev4(rec):
    """The rev 4 key of a census record (#393): objTypes {frame name: the type its metatable names}, set on the frame entry as
    "objType" in the manifest (only where it differs from the kind). The frames keep their rev 3 shape. Empty for an older record."""
    if not isinstance(rec.get("rev"), (int, float)) or rec["rev"] < 4:
        return {}
    types = rec.get("objTypes")
    return {"objTypes": {k: v for k, v in (types.items() if isinstance(types, dict) else []) if isinstance(v, str)}}


def census_rev3(rec):
    """The rev 3 keys of a census record (#369): returns {name: [values]} (None for a nil), cvars {name: default}, fonts
    {name: [path, size, flags]} and qualityColors {"q": [r, g, b, hex]}. Empty for an older record."""
    if not isinstance(rec.get("rev"), (int, float)) or rec["rev"] < 3:
        return {}
    def seq(v):   # a Lua list read back: a list, or a dict with "1".."n" keys
        if isinstance(v, list):
            return v
        if isinstance(v, dict):
            n = int(v.get("n") or max([int(k) for k in v if str(k).isdigit()] or [0]))
            return [v.get(str(i), v.get(i)) for i in range(1, n + 1)]
        return []
    scalar = lambda x: x is None or isinstance(x, (int, float, bool, str))
    returns = {}
    for name, r in (rec.get("returns") or {}).items():
        vals = seq(r)
        if all(scalar(x) for x in vals):
            returns[name] = vals
    fonts = {k: seq(v) for k, v in (rec.get("fonts") or {}).items() if len(seq(v)) == 3}
    qc = rec.get("qualityColors")
    if isinstance(qc, list):   # keys 1..8 with no 0 read back as a list: its first entry is quality 1
        quality = {str(i): seq(v) for i, v in enumerate(qc, 1) if len(seq(v)) == 4}
    else:
        quality = {str(k): seq(v) for k, v in (qc or {}).items() if len(seq(v)) == 4}
    return {"rev": 3, "returns": returns, "cvars": census_unpack(rec.get("cvars")), "fonts": fonts, "qualityColors": quality}

def census_records(files):
    """{build: record} from the CheckThat saved-variables files, each holding one census (the newest of its client).
    The newer date wins when a build is in several files."""
    found = {}
    for f in files:
        db = sv_json(f).get("CheckThatDB")
        glob_db = db.get("global") if isinstance(db, dict) else None
        rec = glob_db.get("census") if isinstance(glob_db, dict) else None
        if isinstance(rec, dict) and rec.get("build") is not None and isinstance(rec.get("globals"), dict):
            build = str(rec["build"])
            if str(rec.get("date") or "") >= str((found.get(build) or {}).get("date") or ""):
                found[build] = rec
    return found

def cmd_census(a):
    if a.diff:
        return census_diff(a.diff[0], a.diff[1])
    wow = a.wow
    if not a.src and not wow and not os.path.isdir(default_src()):
        wow = find_wow()
        if not wow:
            print("error: no saved variables found: pass --wow <game folder> or --src <WTF folder>; CT_WOW and CT_WTF work too (docs/harvesting.md)", file=sys.stderr)
            return 1
    sources = [(a.src or default_src(), None)] if a.src or not wow else wow_sources(wow)[0]
    files = sorted({f for src, _ in sources for f in find_sv(src, ("CheckThat",))})
    try:
        records = census_records(files)
    except Exception as e:
        print("error: could not decode the saved variables: %s" % e, file=sys.stderr)
        return 1
    manifests = [m for m in map(census_manifest, records.values()) if m]
    if not manifests:
        print("error: " + CENSUS_MISSING, file=sys.stderr)
        return 1
    out = a.o or os.path.join(ROOT, "tests", "manifests")
    os.makedirs(out, exist_ok=True)
    for m in sorted(manifests, key=lambda m: (m["client"], m["build"])):
        path = os.path.join(out, "%s-%s.json" % (m["client"], re.sub(r"[^\w.-]", "_", m["build"])))
        with open(path, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(json.dumps(m, indent=1, sort_keys=True, ensure_ascii=False) + "\n")
        print(path)
    return 0

def census_diff(old_path, new_path):
    """Print the names added, removed and changed in type between two manifests."""
    try:
        old, new = (json.load(open(p, encoding="utf-8")) for p in (old_path, new_path))
    except (OSError, ValueError) as e:
        print("error: cannot read a manifest: %s" % e, file=sys.stderr)
        return 1
    def names(m):   # "kind name" -> type, for globals, table members and widget methods
        d = {"global " + k: v for k, v in (m.get("globals") or {}).items()}
        for t, members in (m.get("tables") or {}).items():
            d.update({"member %s.%s" % (t, k): v for k, v in members.items()})
        for w, methods in (m.get("widgets") or {}).items():
            d.update({"method %s:%s" % (w, k): "function" for k in methods})
        # rev 2 manifests: values, strings and enum values compare by value; frames by kind; templates by type.
        d.update({"value %s" % k: repr(v) for k, v in (m.get("values") or {}).items()})
        d.update({"string %s" % k: repr(v) for k, v in (m.get("strings") or {}).items()})
        for e, vals in (m.get("enums") or {}).items():
            d.update({"enum %s.%s" % (e, k): repr(v) for k, v in vals.items()})
        d.update({"frame %s" % k: (f or {}).get("kind", "forbidden" if (f or {}).get("forbidden") else "?") for k, f in (m.get("frames") or {}).items()})
        d.update({"template %s" % k: v or "-" for k, v in (m.get("templates") or {}).items()})
        return d
    a, b = names(old), names(new)
    lines = ["+ %s (%s)" % (k, b[k]) for k in sorted(b.keys() - a.keys())]
    lines += ["- %s (%s)" % (k, a[k]) for k in sorted(a.keys() - b.keys())]
    lines += ["~ %s: %s -> %s" % (k, a[k], b[k]) for k in sorted(a.keys() & b.keys()) if a[k] != b[k]]
    for l in lines:
        print(l)
    added = sum(l[0] == "+" for l in lines); removed = sum(l[0] == "-" for l in lines)
    print("%d added, %d removed, %d changed type" % (added, removed, len(lines) - added - removed))
    return 0


def save_errors(dest, glob_db, h, rids=()):
    """Keep the saved Lua error lines and their call stacks (they are not part of a run) next to the run copies."""
    if not isinstance(glob_db, dict):
        return
    errs, stacks = glob_db.get("errors"), glob_db.get("errorStacks")
    errs, stacks = errs if isinstance(errs, list) else [], stacks if isinstance(stacks, list) else []
    if errs or stacks:
        os.makedirs(os.path.join(dest, "errors"), exist_ok=True)
        with open(os.path.join(dest, "errors", h + ".json"), "w", encoding="utf-8") as fh:
            json.dump({"format": JSON_FORMAT, "runs": list(rids), "errors": errs, "errorStacks": stacks}, fh, indent=1)

def load_errors(dest, rid=None):
    """({key: error line}, {key: call stack}) from the collected saved-variables copies. The key is <time>.<counter> and is only
    unique inside one game session, so with rid only the copies that hold that run count."""
    errs, stacks = {}, {}
    for p in sorted(glob.glob(os.path.join(dest or "", "errors", "*.json"))):
        try:
            with open(p, encoding="utf-8") as fh:
                d = json.load(fh)
        except (ValueError, OSError):
            continue
        if rid is not None and d.get("runs") and rid not in d["runs"]:
            continue
        for lines, into in ((d.get("errors"), errs), (d.get("errorStacks"), stacks)):
            for line in lines or []:
                if isinstance(line, str) and " " in line:
                    into.setdefault(line.split(" ", 1)[0], line.split(" ", 1)[1])
    return errs, stacks

def collect_src(src, base, dest, want=(WATCH, ()), defined=None):
    os.makedirs(os.path.join(dest, "sv"), exist_ok=True)
    os.makedirs(os.path.join(dest, "runs"), exist_ok=True)
    new_sv = new_runs = failed = 0
    for f in find_sv(src, want[0], want[1], defined):
        with open(f, "rb") as fh:
            data = fh.read()
        mt = os.path.getmtime(f)
        print("source: %s, modified %s, %s ago" % (os.path.relpath(f, base), time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(mt)), age(time.time() - mt)))
        h = hashlib.sha1(data).hexdigest()[:10]
        rel = os.path.relpath(f, base).replace(os.sep, "__")
        out = os.path.join(dest, "sv", "%s.%s.lua" % (rel[:-4], h))
        if not os.path.exists(out):
            shutil.copyfile(f, out); new_sv += 1
        if os.path.basename(f) == "CheckThat.lua":
            try:
                db = sv_json(f).get("CheckThatDB") or {}   # an empty Lua table decodes to a list
            except Exception as e:
                print("error: could not decode %s: %s" % (f, e), file=sys.stderr); failed += 1
                note_problem(dest, "could not decode %s (%s): %s" % (os.path.relpath(f, base), h, e)); continue
            glob_db = db.get("global") if isinstance(db, dict) else None
            save_errors(dest, glob_db, h, [str(k) for k in ((glob_db or {}).get("runs") or db.get("runs") or {})] if isinstance(glob_db, dict) else [])
            runs = (glob_db.get("runs") if isinstance(glob_db, dict) else None) or (db.get("runs") if isinstance(db, dict) else None) or {}
            if not isinstance(runs, dict):
                runs = {}
            future = glob_db.get("future") if isinstance(glob_db, dict) else None   # runs a newer CheckThat set aside: refused below, and said so
            future = future if isinstance(future, dict) else {}
            for table, rid, run in [("runs", k, v) for k, v in runs.items()] + [("future", k, v) for k, v in future.items()]:   # each table on its own: an id can be in both
                if not isinstance(run, dict):
                    continue
                run = dict(run); run.setdefault("runId", rid)
                try:
                    res = write_revision(dest, run)
                except MajorError as e:
                    print("warning: run %r not stored: %s" % (rid, e), file=sys.stderr)
                    set_refused(dest, rid, run.get("revision"), " ".join(str(e).split())); continue
                except (ValueError, OSError, TypeError) as e:
                    print("skip run %r: %s" % (rid, e), file=sys.stderr)
                    note_problem(dest, "run %s was not stored: %s" % (rid, " ".join(str(e).split()))); continue
                if res != "conflict":
                    clear_refused(dest, rid, run.get("revision"))
                if res == "new":
                    new_runs += 1
                elif res == "conflict":
                    msg = "run %s revision %s already stored with different content; kept the first (two testers may share an id); new copy in sv/*.%s.lua" % (rid, run.get("revision"), h)
                    print("warning: " + msg, file=sys.stderr)
                    note_problem(dest, msg)
    return new_sv, new_runs, failed


SHOT_EXT = (".jpg", ".jpeg", ".png", ".tga")


SHOT_SKEW_HINT = 120   # a loose screenshot this close to an attempt may be clock skew, not a late photo
SHOT_NEAR = 3600   # a screenshot this many seconds from an attempt, outside its window, is reported; older files are not ours to count
SHOT_CLIENT = {"_classic_era_": "classic-era", "_forever_": "forever-camelot"}


def collect_shots(dest, shots_dir, all_shots=False, slack=2):
    """Copy screenshots whose mtime falls inside a step attempt window (plus slack seconds each side) into runs/<id>/shots/.
    Returns (copied, loose): loose lists (file, run, step, gap in seconds) for each file that fits no window but lies within SHOT_NEAR of one.
    A file inside a window is matched whether or not an earlier collect copied it. all_shots copies loose files to runs/<id>/unassigned-shots/."""
    if not shots_dir or not os.path.isdir(shots_dir):
        return 0, []
    files = []
    for name in os.listdir(shots_dir):
        if name.lower().endswith(SHOT_EXT):
            p = os.path.join(shots_dir, name)
            files.append((os.path.getmtime(p), name, p))
    client = next((v for k, v in SHOT_CLIENT.items() if k in shots_dir.replace("\\", "/")), None)
    wins = []   # (run id, plan position, step, start, end)
    for rid, run in sorted(latest_runs(dest).items()):
        pos = {s: i for i, s in enumerate(step_ids(run))}
        for sid, rec in (run.get("steps") or {}).items():
            for at in rec.get("attempts", []):
                start = at.get("started")
                if isinstance(start, (int, float)):
                    wins.append((rid, pos.get(sid, 0), sid, start, at.get("finished") or start + 900, run.get("client")))
    copied, loose = 0, []
    for mt, name, p in sorted(files):
        inside = [w for w in wins if w[3] - slack <= mt <= w[4] + slack]
        for rid, _, sid, _, _, _ in inside:
            out = os.path.join(dest, "runs", safe_name(rid), "shots", "%s__%s" % (safe_name(sid), safe_name(name)))
            if not os.path.exists(out):
                os.makedirs(os.path.dirname(out), exist_ok=True)
                shutil.copyfile(p, out); copied += 1
        if inside:
            continue
        pool = [w for w in wins if client and w[5] == client] or wins   # prefer a run of this folder's client
        if not pool:
            continue
        near = min(pool, key=lambda w: (max(w[3] - mt, mt - w[4], 0), w[0], w[1]))
        gap = int(max(near[3] - mt, mt - near[4], 0))
        if gap > SHOT_NEAR:
            continue
        loose.append((name, near[0], near[2], gap))
        if all_shots:
            out = os.path.join(dest, "runs", safe_name(near[0]), "unassigned-shots", safe_name(name))
            if not os.path.exists(out):
                os.makedirs(os.path.dirname(out), exist_ok=True)
                shutil.copyfile(p, out)
    return copied, loose


def run_shots(dest, rid):
    d = os.path.join(dest, "runs", rid, "shots")
    out = {}
    if os.path.isdir(d):
        for f in sorted(os.listdir(d)):
            out.setdefault(f.split("__", 1)[0], []).append(f)
    return out


def latest_runs(dest, skipped=None, *, verify_identity=False):
    """The newest readable revision of each run. skipped, when given, gets (run id, file, reason) for each newer revision that was unreadable."""
    runs = {}
    for rp in glob.glob(os.path.join(dest, "runs", "*")):
        for p in reversed(rev_files(rp)):   # newest readable revision; status names a damaged one
            try:
                runs[os.path.basename(rp)] = read_revision(p) if verify_identity else read_run(p)
                break
            except (ValueError, OSError) as e:
                if skipped is not None:
                    skipped.append((os.path.basename(rp), os.path.basename(p), " ".join(str(e).split())))
    if skipped is not None:
        try:
            refused = load_refused(dest)
        except ValueError as exc:
            skipped.append(("index", "refused.json", str(exc)))
            refused = {}
        for rid, info in sorted(refused.items()):
            skipped.append((rid, "the collected copy", info.get("reason", "")))
    return runs

def read_revision(path):
    """Check the collector's file identity when the run supplies it. Legacy exports may omit either field."""
    run = read_run(path)
    rid = os.path.basename(os.path.dirname(path))
    if "runId" in run and (not isinstance(run["runId"], str) or safe_name(run["runId"]) != rid):
        raise ValueError("run ID does not match its folder")
    revision = int(os.path.splitext(os.path.basename(path))[0][1:])
    if "revision" in run and (type(run["revision"]) is not int or run["revision"] != revision):
        raise ValueError("revision does not match its file")
    return run


def rev_files(rp):
    """Revision files of one run, oldest first. A file that is not r<number>.json is not a revision."""
    found = [(int(m.group(1)), p) for p in glob.glob(os.path.join(rp, "r*.json")) for m in [re.fullmatch(r"r(\d+)\.json", os.path.basename(p))] if m]
    return [p for _, p in sorted(found)]

def _pos(v):
    return isinstance(v, int) and not isinstance(v, bool) and v >= 1

CHECK_STRINGS = ("why", "kind", "scope", "source", "label", "rule", "shape", "observed")

def outcome_ok(o):
    """An outcome and, when it has them, its check detail, as schema/run-results.schema.json says: counts are whole numbers,
    text is text, and there are at most three hits, each {n >= 1, ...}."""
    if not isinstance(o, dict):
        return False
    hits = o.get("hits", [])
    if not isinstance(hits, list) or len(hits) > 3:
        return False
    for h in hits:
        if not (isinstance(h, dict) and _pos(h.get("n")) and (h.get("item") is None or _pos(h.get("item")))
                and all(h.get(k) is None or isinstance(h[k], str) for k in ("line", "value"))):
            return False
    if o.get("scope") not in (None, "attempt", "session") or o.get("since") not in (None, "run") or o.get("trimmed") not in (None, True):
        return False
    return all(o.get(k) is None or isinstance(o[k], str) for k in CHECK_STRINGS) \
        and all(o.get(k) is None or (isinstance(o[k], int) and not isinstance(o[k], bool) and o[k] >= 0) for k in ("matched", "window")) \
        and (o.get("stoppedAt") is None or _pos(o.get("stoppedAt"))) and (o.get("unchecked") is None or _pos(o.get("unchecked")))

SUPPORTED_MAJOR = 1   # the `ct` of the run record this tool reads (CheckThat/Model/Run.lua Run.MAJOR); a higher one is refused, never guessed at

class MajorError(ValueError):
    """A run this tool must not interpret: a newer major format, or a `ct` that is not a whole number."""

def check_major(run):
    """An absent ct is a run from before it was kept. A present one must be a whole number from 1 to SUPPORTED_MAJOR (2.0 is 2)."""
    if not isinstance(run, dict) or "ct" not in run:
        return
    c = run["ct"]
    if isinstance(c, bool) or not isinstance(c, (int, float)) or c != c or c in (float("inf"), float("-inf")) or c != int(c) or c < 1:
        raise MajorError("ct %r is not a whole number from 1: not a run this tool can read" % (c,))
    if int(c) > SUPPORTED_MAJOR:
        raise MajorError("format %d is newer than this tool reads (%d): use a newer tools folder" % (int(c), SUPPORTED_MAJOR))

def refused_path(dest):
    return os.path.join(dest, "refused.json")

def load_refused(dest):
    try:
        with open(refused_path(dest), encoding="utf-8") as fh:
            data = json.load(fh)
    except FileNotFoundError:
        return {}
    except (OSError, ValueError) as exc:
        raise ValueError("cannot read refused.json: " + str(exc)) from exc
    if not isinstance(data, dict) or any(not isinstance(info, dict) or not isinstance(info.get("reason"), str)
                                         for info in data.values()):
        raise ValueError("invalid refused.json records")
    return data


def save_refused(dest, data):
    # A stopped collector must leave the previous refusal index intact.
    tmp = tempfile.NamedTemporaryFile("w", dir=dest, delete=False, encoding="utf-8")
    try:
        with tmp:
            json.dump(data, tmp, indent=1, sort_keys=True)
        os.replace(tmp.name, refused_path(dest))
    except BaseException:
        os.unlink(tmp.name)
        raise


def set_refused(dest, rid, revision, reason):
    """Keep the newest refusal when several sources contain the same run."""
    d = load_refused(dest)
    old = d.get(rid, {}).get("revision")
    if isinstance(old, int) and (not isinstance(revision, int) or revision < old):
        return
    d[rid] = {"revision": revision, "reason": reason}
    save_refused(dest, d)


def clear_refused(dest, rid, stored_revision=None):
    """Drop the refusal of a run once a revision at least as new as the refused one is stored."""
    d = load_refused(dest)
    refused = d.get(rid, {}).get("revision")
    if rid in d and not (isinstance(refused, int) and (not isinstance(stored_revision, int) or stored_revision < refused)):
        d.pop(rid)
        save_refused(dest, d)


def read_run(path):
    """One stored revision. Raises ValueError (or OSError) when it is not a run record."""
    with open(path, encoding="utf-8") as fh:
        run = json.load(fh)
    check_major(run)   # before the shape: a newer format may have changed it
    if isinstance(run, dict) and run.get("steps") == []:
        run["steps"] = {}   # an empty Lua table decodes to a list
    if not isinstance(run, dict) or not isinstance(run.get("steps"), dict) or not isinstance(run.get("order", []), list):
        raise ValueError("not a run record")
    cats = run.get("categories", [])
    if (not all(isinstance(s, str) for s in run.get("order", []))
            or not isinstance(cats, list) or not all(isinstance(c, dict) and isinstance(c.get("id"), str) for c in cats)
            or not isinstance(run.get("cat", {}), dict) or not isinstance(run.get("selected", {}), dict)):
        raise ValueError("not a run record")
    for rec in run["steps"].values():   # the readers below call .get on each of these
        ats = rec.get("attempts", []) if isinstance(rec, dict) else None
        if not isinstance(ats, list) or not all(isinstance(a, dict) and isinstance(a.get("outcomes", []), list) and all(outcome_ok(o) for o in a.get("outcomes", []))
                                                and isinstance(a.get("excerpt", {}), dict) for a in ats):
            raise ValueError("a step record is malformed")
        if not isinstance(rec.get("verdict", ""), str) or not all(isinstance(a.get(k), (str, type(None))) for a in ats for k in ("verdict", "note", "by")):
            raise ValueError("a step record is malformed")
    return run


def by_checkthat(rec):
    """True when the runner, not the player, recorded the step's last result (an auto step)."""
    done = [a for a in rec.get("attempts") or [] if a.get("verdict")]   # an open retry has no result yet
    return rec.get("verdict") != "pending" and bool(done) and done[-1].get("by") == "auto"   # Undo reopens the step


def evidence_state(rec):
    """met, bad, missing or none: the required checks of the step's last finished attempt. A step reopened by Undo or a rerun has none."""
    if rec.get("verdict") == "pending":
        return "none"
    done = [a for a in rec.get("attempts") or [] if a.get("verdict")]
    outs = [o for o in (done[-1].get("outcomes") or []) if not o.get("diagnostic")] if done else []
    if not outs:
        return "none"
    results = {o.get("result") for o in outs}
    if "fail" in results:
        return "bad"
    return "met" if results == {"pass"} else "missing"   # an outcome without a result is not evidence


def category_rule(c):
    """red, yellow, green, blue or grey from step counts (the rule in CheckThat/Model/Run.lua, checked by one shared fixture)."""
    g = lambda k: c.get(k, 0)
    resolved = g("pass") + g("partial") + g("fail") + g("skip")
    open_ = g("pending") + g("unverified")
    if g("fail") > 0:
        return "red"
    if g("partial") > 0 or g("unverified") > 0:
        return "yellow"
    if open_ == 0 and g("pass") > 0:
        return "green"
    if open_ > 0:
        return "blue"
    return "grey"


def category_states(r):
    """[(id, title, state, resolved, total)] for a run that holds categories; state is off when the tester did not pick it."""
    out = []
    for cat in r.get("categories") or []:
        c = {}
        for sid, cid in (r.get("cat") or {}).items():
            v = (r.get("steps") or {}).get(sid, {}).get("verdict")
            if cid == cat["id"] and v not in ("deselected", "inapplicable", None):
                c[v] = c.get(v, 0) + 1
        total = sum(c.values())
        resolved = sum(c.get(k, 0) for k in ("pass", "partial", "fail", "skip"))
        picked = (r.get("selected") or {}).get(cat["id"])
        out.append((cat["id"], cat.get("title", cat["id"]), category_rule(c) if picked else "off", resolved, total))
    return out


def step_ids(r):
    """Steps in plan order, then any other recorded step (one the client does not use) in name order."""
    order = list(dict.fromkeys(r.get("order") or []))
    return order + sorted(s for s in (r.get("steps") or {}) if s not in order)


def awaiting_retry(rec):
    """A pending step that Undo or a rerun reopened. The flag is trusted only on a pending step (an older CheckThat can finish it without clearing it);
    a run saved before the flag has none, so a pending step with a finished attempt counts too."""
    return rec.get("verdict") == "pending" and (rec.get("reopened") is True or any(a.get("verdict") for a in rec.get("attempts") or []))


def step_table(r, only=None):
    """One row per step in plan order: step, verdict, evidence, attempts, note. only limits it to some step ids."""
    rows = [("step", "verdict", "evidence", "attempts", "note")]
    for sid in step_ids(r):
        if only is not None and sid not in only:
            continue
        rec = (r.get("steps") or {}).get(sid)
        if rec is None:
            rows.append((sid, "unverified", "none", "0", classify(None)[1]))
            continue
        done = [a for a in rec.get("attempts") or [] if a.get("verdict")]
        reopened = awaiting_retry(rec)   # Undo or a rerun: the older attempt no longer speaks for the step
        note = "awaiting retry" if reopened else " ".join(((done[-1].get("note") or "") if done else "").splitlines())   # splitlines also splits Unicode line breaks
        if len(note) > 40:
            note = note[:37] + "..."
        stale = rec.get("macroStale")
        if isinstance(stale, int) and stale > 0:
            note = ((note + "; ") if note else "") + "%d stale macro press%s" % (stale, "" if stale == 1 else "es")
        rows.append((sid, str(rec.get("verdict", "?")), evidence_state(rec), str(len(rec.get("attempts") or [])), note))
    widths = [max(len(row[i]) for row in rows) for i in range(4)]
    return ["  ".join(c.ljust(widths[i]) for i, c in enumerate(row[:4])) + ("  " + row[4] if row[4] else "") for row in rows]


CHECK_KEYS = ("kind", "scope", "since", "source", "label", "matched", "window", "unchecked", "stoppedAt", "trimmed")

def outcome_view(index, o, lines=False):
    """One check outcome as plain data for other tools. Line text, values and observed state are left out unless lines is set,
    because log lines can hold private data. Positions (n) and counts are always there."""
    v = {"index": index, "result": o.get("result"), "why": o.get("why"), "diagnostic": bool(o.get("diagnostic"))}
    v.update({k: o[k] for k in CHECK_KEYS if o.get(k) is not None})
    rule = o.get("rule") if lines else o.get("shape")   # the full rule holds the plan's literals, which can be a log line: it needs --lines
    if rule is not None:
        v["rule"] = rule
    hits = []
    for h in o.get("hits") or []:
        hv = {k: h[k] for k in ("n", "item") if h.get(k) is not None}
        if lines:
            hv.update({k: h[k] for k in ("line", "value") if h.get(k) is not None})
        hits.append(hv)
    if hits:
        v["hits"] = hits
    if lines and o.get("observed") is not None:
        v["observed"] = o["observed"]
    return v

def check_where(o):
    """The words after a check's source that say which lines it read: the whole log, the lines since the run started, or
    (nothing) the attempt's new lines. The report and ct browse both use it (#348)."""
    return ", whole log" if o.get("scope") == "session" else ", since the run started" if o.get("since") == "run" else ""

def marks_excerpt(o):
    """Whether a check's hit positions count from the attempt's first new line, as the excerpt's do."""
    return o.get("scope") != "session" and o.get("since") != "run"

def unchecked_text(o):
    """The lines or facts a pattern could not be run on, or None when there were none."""
    return "%d not checked (they took too long)" % o["unchecked"] if o.get("unchecked") else None

def check_lines(at):
    """The checks of an attempt that did not pass, with what they looked at: rule, counts and the lines that decided them."""
    out = []
    for i, o in enumerate(at.get("outcomes") or [], 1):
        if o.get("result") == "pass" or not o.get("rule"):
            continue
        bits = [o.get("source") and o["source"] + check_where(o)]
        if o.get("matched") is not None and o.get("window") is not None:
            bits.append("%d of %d line%s matched" % (o["matched"], o["window"], "" if o["window"] == 1 else "s"))
        bits.append(unchecked_text(o))
        if o.get("stoppedAt") is not None:
            bits.append("stopped at item %d" % o["stoppedAt"])
        if o.get("trimmed"):
            bits.append("lines dropped to keep the export small")
        out.append("    check %d (%s, %s): %s%s" % (i, "diagnostic" if o.get("diagnostic") else "required", o.get("result"), o["rule"],
                                                  "  [" + "; ".join(b for b in bits if b) + "]" if any(bits) else ""))
        if o.get("observed") is not None:
            out.append("      saw: %s" % o["observed"])
        for h in o.get("hits") or []:
            out.append("      %s%s: %s%s" % ("item %d at line " % h["item"] if h.get("item") else "line ", h["n"], h.get("line", ""), "   (value %s)" % h["value"] if h.get("value") is not None else ""))
    return out

def unticked(at):
    """The positions (from 1) of the listed actions the player did not tick, or None when the attempt has no ticks (formatRev 6)."""
    ticks = at.get("ticks")
    if not isinstance(ticks, list) or not ticks:
        return None
    return [i for i, t in enumerate(ticks, 1) if t is False or t is None]

def attempt_lines(at, stack_keys, errs, stacks, ambiguous):
    note = at.get("note")
    outs = [o for o in (at.get("outcomes") or []) if o.get("result") != "pass"]
    out = ["  attempt %s: %s%s%s%s" % (at.get("n"), at.get("verdict"), " at run start" if at.get("at") == "start" else "",
           " note=" + note if note else "",
           " evidence=" + ",".join("%s(%s)" % (o.get("result"), o.get("why", "")) for o in outs) if outs else "")]
    left = unticked(at)
    if left and at.get("verdict") != "pass":
        out.append("    actions not ticked: %s (of %d)" % (", ".join(map(str, left)), len(at["ticks"])))
    out.extend(check_lines(at))
    marked = {}   # source -> positions of the lines that decided a check, within the new lines the excerpt starts from
    for o in at.get("outcomes") or []:
        if o.get("result") != "pass" and marks_excerpt(o):   # other positions count from elsewhere
            marked.setdefault(o.get("source"), set()).update(h["n"] for h in o.get("hits") or [])
    for src, lines in sorted((at.get("excerpt") or {}).items()):
        out.append("    log %s, %d new line%s:" % (src, len(lines), "" if len(lines) == 1 else "s"))
        out.extend(("    > " if i in marked.get(src, ()) else "      ") + str(line) for i, line in enumerate(lines, 1))
    for key in stack_keys:
        out.append("    error %s%s: %s" % (key, " (time also fits another attempt)" if key in ambiguous else "", errs.get(key, "(error line no longer saved)")))
        out.append("      stack: " + stacks[key])
    return out

def stored_id(rid, r):
    """The run id as the game wrote it. The folder name is a safe version of it (a non-ASCII id differs)."""
    return r.get("runId") if isinstance(r.get("runId"), str) else rid

def stack_hits(r, stacks):
    """{(step, attempt n): [stack keys]} for stacks raised inside the attempt's open time, and the keys that fit more than one attempt.
    The key is <time>.<counter>; time has whole-second precision, so a match is a candidate, not proof."""
    hits, count = {}, {}
    for key in stacks:
        try:
            sec = int(key.split(".")[0])
        except ValueError:
            continue
        for sid, rec in (r.get("steps") or {}).items():
            for at in rec.get("attempts") or []:
                s, f = at.get("started"), at.get("finished")
                if isinstance(s, (int, float)) and isinstance(f, (int, float)) and s <= sec <= f:
                    hits.setdefault((sid, at.get("n")), []).append(key)
                    count[key] = count.get(key, 0) + 1
    return hits, {k for k, n in count.items() if n > 1}

def run_warnings(runs, expect_version=None, digest=None, addon=None, title=None):
    """Warnings about the build a run used: the tested addon's version, CheckThat's own version against this tools bundle, and
    the plan digest. A run with no record of a field says nothing about it."""
    bundle = tools_version()
    out, told = [], set()
    for rid, r in sorted(runs.items()):
        if (addon and r.get("addon") != addon) or (title and r.get("planTitle") != title):
            continue  # another addon's run or a partner role's plan is not judged against this plan
        if expect_version and r.get("targetVersion") and r["targetVersion"] != expect_version:
            out.append("run %s tested addon version %s, not the expected %s: its results do not count for that build" % (rid, r["targetVersion"], expect_version))
        if bundle and r.get("writerVersion") and r["writerVersion"] != bundle and r["writerVersion"] not in told:
            told.add(r["writerVersion"])
            out.append("run %s was written by CheckThat %s but these tools are %s: reinstall the skill if the report looks wrong" % (rid, r["writerVersion"], bundle))
        if digest and r.get("planDigest") and r["planDigest"] != digest:
            out.append("run %s used plan %s, the plan file is %s now: edits since that run are untested" % (rid, r["planDigest"], digest))
    return out


def verdict_counts(r):
    """Saved verdicts, separate from the evidence-adjusted result counts."""
    return collections.Counter(rec.get("verdict", "?") for rec in (r.get("steps") or {}).values())


def report_text(runs, dest=None, stacks=True, failed_only=False, step=None):
    """The Markdown report. failed_only keeps the runs and steps that failed or are unverified. step (one id) shows every attempt of that step."""
    out = ["# CT report", ""]
    for rid, r in sorted(runs.items()):
        records = r.get("steps") or {}
        results = {sid: classify(records.get(sid))[0] for sid in step_ids(r)}
        failed = {sid for sid, result in results.items() if result in ("fail", "unverified")}
        only = {step} if step else failed if failed_only else None
        if failed_only and not only:
            continue
        errs, stks = load_errors(dest, stored_id(rid, r)) if stacks and dest else ({}, {})
        counts = verdict_counts(r)
        out.append("## %s (%s, rev %s)" % (rid, r.get("planTitle", r.get("addon")), r.get("revision")))
        out.append("client %s build %s character %s" % (r.get("client"), r.get("build"), r.get("character")))
        auto = sum(1 for rec in records.values() if by_checkthat(rec))
        out.append("counts: " + ", ".join("%s=%d" % kv for kv in sorted(counts.items())) + (", auto=%d" % auto if auto else ""))
        cats = category_states(r)
        if cats:
            out.append("categories: " + ", ".join("%s %s %d/%d" % (cid, state, res, tot) if state != "off" else "%s not picked" % cid
                                                   for cid, _, state, res, tot in cats))
        hits, ambiguous = stack_hits(r, stks)
        bad = [results[sid] for sid in failed]
        out.append("result: " + ("FAIL" if "fail" in bad else "UNVERIFIED" if bad else "ok") + (" (%d fail, %d unverified)" % (bad.count("fail"), bad.count("unverified")) if bad else ""))
        if counts["pending"] or counts["skip"]:
            out.append("Outstanding checks include %d pending and %d skipped." % (counts["pending"], counts["skip"]))
        out.append("")
        out.extend(step_table(r, only))
        out.append("")
        for sid in results:
            if only is not None and sid not in only:
                continue
            rec = records.get(sid)
            if rec is None:
                out.append("- %s: unverified, %s" % (sid, classify(None)[1]))
                continue
            for at in rec.get("attempts") or []:
                if "finishedBuild" in at:
                    out.append("- %s attempt %s opened on build %s and finished on build %s." %
                               (sid, at.get("n"), at.get("build", r.get("build")), at["finishedBuild"]))
                elif at.get("build") and at["build"] != r.get("build"):
                    out.append("- %s attempt %s ran on build %s." % (sid, at.get("n"), at["build"]))
            shots = (run_shots(dest, rid) if dest else {}).get(sid, [])
            mark = ", recorded by CheckThat" if by_checkthat(rec) else ""
            settled = rec.get("verdict") in ("pass", "skip", "inapplicable") and sid not in failed and not step   # a pass its evidence contradicts keeps its detail
            def bad_check(at):
                return any(o.get("result") != "pass" for o in at.get("outcomes") or [])
            earlier = [at for at in rec.get("attempts", []) if at.get("verdict") in ("fail", "unverified") or bad_check(at)] if settled else []   # a pass with a failed diagnostic shows it
            head = "- %s: %s%s%s" % (sid, rec.get("verdict"), mark, (", screenshots: " + ", ".join(shots)) if shots else "")
            if (shots or mark or earlier) and settled:
                bad = [at for at in earlier if at.get("verdict") in ("fail", "unverified")]
                odd = len(earlier) - len(bad)
                out.append(head + (", after %d earlier failed or unverified attempt%s" % (len(bad), "" if len(bad) == 1 else "s") if bad else "")
                             + (", with %d failed or unverified check%s kept" % (odd, "" if odd == 1 else "s") if odd else ""))
            if settled and not earlier:
                continue
            if not settled:
                out.append(head)
            for at in (earlier if settled else rec.get("attempts", [])):
                out.extend(attempt_lines(at, hits.get((sid, at.get("n")), []) if step or at.get("verdict") in ("fail", "unverified") else [], errs, stks, ambiguous))
        out.append("")
    if failed_only and len(out) == 2:
        out.append("no failed or unverified steps")
    return "\n".join(out)



# ---------------------------------------------------------------- results for machines

SKIP_WHY = {"pending": "not run", "skip": "skipped by the tester", "deselected": "category not picked", "inapplicable": "not for this client"}

def classify(rec):
    """(result, why): pass, partial, fail, unverified or skipped. One rule for every report format and --strict.
    A pass or partial claim is held to its required evidence: a contradicted check is a fail, a check with no result is unverified."""
    if rec is None:
        return "unverified", "the run has no record of this step"
    v = rec.get("verdict")
    done = [a for a in rec.get("attempts") or [] if a.get("verdict")]
    last = done[-1] if done else {}
    bits = [last.get("note") or ""] + ["%s(%s)" % (o.get("result"), o.get("why", "")) for o in (last.get("outcomes") or []) if o.get("result") != "pass" and not o.get("diagnostic")]
    why = " ".join(" ".join(b for b in bits if b).split())
    if v in ("pass", "partial"):
        ev = evidence_state(rec)
        if ev == "bad":
            return "fail", why or "a required check was contradicted"
        if ev == "missing":
            return "unverified", why or "a required check has no result"
        return v, why
    if v == "fail":
        return "fail", why or "failed"
    if v == "unverified":
        return "unverified", why or "no evidence"
    if awaiting_retry(rec):
        return "skipped", "awaiting retry"
    if v == "inapplicable" and isinstance(rec.get("unmet"), str):
        return "skipped", "not for this character: " + rec["unmet"]   # a requirement it does not meet (formatRev 6)
    return "skipped", SKIP_WHY.get(v, "no result")

def run_model(rid, r, stacks=None, lines=False):
    """The run as plain data. stacks is {(step, attempt n): [text]} and is left out unless asked for. Each step lists, for every attempt
    that has a check that did not pass, those checks with what they looked at (positions and counts; line text only with lines)."""
    steps, counts = [], {}
    for sid in step_ids(r):
        rec = (r.get("steps") or {}).get(sid)
        result, why = classify(rec)
        rec = rec or {}
        counts[result] = counts.get(result, 0) + 1
        done = [a for a in rec.get("attempts") or [] if a.get("verdict")]
        s = {"id": sid, "category": (r.get("cat") or {}).get(sid), "attempt": done[-1].get("n") if done else None, "result": result, "verdict": rec.get("verdict"), "reason": why,
             "attempts": len(rec.get("attempts") or []), "awaitingRetry": awaiting_retry(rec), "recordedByCheckThat": by_checkthat(rec),
             "macroStale": rec.get("macroStale") if isinstance(rec.get("macroStale"), int) else 0}
        builds = []
        for a in rec.get("attempts") or []:
            if a.get("build") or "finishedBuild" in a:
                builds.append(dict(attempt=a.get("n"), build=a.get("build", r.get("build"))))
                if "finishedBuild" in a:
                    builds[-1]["finishedBuild"] = a["finishedBuild"]
        if builds:
            s["attemptBuilds"] = builds
        if done and unticked(done[-1]) is not None:
            s["unticked"] = unticked(done[-1])   # actions of the last finished attempt the player did not tick
        if done and done[-1].get("at") == "start":
            s["atStart"] = True
        if rec.get("verdict") == "inapplicable" and isinstance(rec.get("unmet"), str):
            s["unmet"] = rec["unmet"]
        checks = []
        for at in rec.get("attempts") or []:
            outs = [outcome_view(i, o, lines) for i, o in enumerate(at.get("outcomes") or [], 1) if o.get("result") != "pass"]
            if outs:
                checks.append({"attempt": at.get("n"), "verdict": at.get("verdict"), "outcomes": outs})
        if checks:
            s["checks"] = checks
        if stacks:
            # Stacks belong to the attempt that was open; a step that failed and then passed keeps them too.
            last = done[-1] if done else None
            per = [{"attempt": at.get("n"), "stacks": stacks[(sid, at.get("n"))]} for at in rec.get("attempts") or []
                   if (at.get("verdict") in ("fail", "unverified") or (at is last and result in ("fail", "unverified"))) and stacks.get((sid, at.get("n")))]
            if per:
                s["attemptStacks"] = per
            if result in ("fail", "unverified"):
                s["stacks"] = [t for p in per for t in p["stacks"]]
        steps.append(s)
    return {"runId": rid, "addon": r.get("addon"), "plan": r.get("planTitle"), "revision": r.get("revision"), "formatRev": r.get("formatRev"),
            "writerVersion": r.get("writerVersion"), "targetVersion": r.get("targetVersion"), "client": r.get("client"),
            "build": r.get("build"), "character": r.get("character"), "counts": counts, "verdictCounts": verdict_counts(r),
            **{k: r[k] for k in ("endedAt", "planDigest") if r.get(k) is not None},
            "categories": [{"id": c, "title": t, "state": st, "resolved": a, "total": b} for c, t, st, a, b in category_states(r)],
            "steps": steps}

def models(runs, dest=None, with_stacks=False, with_lines=False):
    out = []
    for rid, r in sorted(runs.items()):
        errs, stks = load_errors(dest, stored_id(rid, r)) if with_stacks and dest else ({}, {})
        hits, ambiguous = stack_hits(r, stks)
        label = lambda key: "%s%s: %s" % (key, " (time also fits another attempt)" if key in ambiguous else "", stks[key])
        out.append(run_model(rid, r, {k: [label(key) for key in v] for k, v in hits.items()} if with_stacks else None, with_lines))
    return out

def bad_steps(ms):
    return sum(m["counts"].get("fail", 0) + m["counts"].get("unverified", 0) for m in ms)

# Every JSON document ct.py prints or writes for a reader carries "format" (#251). It rises when a key changes
# meaning or goes; a new key does not raise it, and readers ignore keys they do not know.
JSON_FORMAT = 1
# The commands whose arguments and output are a promise from 1.0 (docs/tools-guide.md lists them). The others are
# maintainer tools: their help says the output may change.
# from-md, sv2json and drift are stable because the shipped skills run them.
STABLE_COMMANDS = ("init", "check", "check-plan", "verify-addon", "validate", "compile", "coverage", "replay", "offline", "replay-flow", "lines", "decode", "from-md", "sv2json",
                   "collect", "doctor", "drift", "capture-drift", "report", "show", "browse", "status", "import-results", "diff", "trend", "setup", "recordings", "test", "mutate", "slots")
MAINTAINER_COMMANDS = ("visual", "drift-total", "census", "census-diff", "shapes", "values", "gaps", "behavior")
MAINTAINER_NOTE = "maintainer tool, output may change: "

def report_json(runs, dest=None, with_stacks=False, with_lines=False):
    ms = models(runs, dest, with_stacks, with_lines)
    totals = {}
    for m in ms:
        for k, n in m["counts"].items():
            totals[k] = totals.get(k, 0) + n
    return json.dumps({"format": JSON_FORMAT, "runs": ms, "totals": totals, "ok": bool(ms) and bad_steps(ms) == 0}, indent=1, sort_keys=True)

def report_junit(runs, dest=None, with_stacks=False, with_lines=False):
    """JUnit XML: a suite for each run category, a case for each step. Fail and unverified are failures (type tells them apart);
    partial passes with its note in system-out; pending, skip, deselected and inapplicable are skipped."""
    from xml.etree import ElementTree as ET
    ok = lambda c: c in "\t\n\r" or 0x20 <= ord(c) <= 0xD7FF or 0xE000 <= ord(c) <= 0xFFFD or ord(c) >= 0x10000
    clean = lambda s: "".join(c if ok(c) else "?" for c in str(s))   # XML 1.0 has no place for most control characters
    root = ET.Element("testsuites")
    for m in models(runs, dest, with_stacks, with_lines):
        groups = {}
        for s in m["steps"]:
            groups.setdefault(s["category"] or "uncategorized", []).append(s)
        for cat, steps in groups.items():
            c = lambda *rs: sum(1 for s in steps if s["result"] in rs)
            suite = ET.SubElement(root, "testsuite", name=clean("%s/%s" % (m["runId"], cat)), tests=str(len(steps)),
                                  failures=str(c("fail", "unverified")), errors="0", skipped=str(c("skipped")))
            for s in steps:
                case = ET.SubElement(suite, "testcase", classname=clean(m["runId"]), name=clean(s["id"]))
                if s["result"] in ("fail", "unverified"):
                    f = ET.SubElement(case, "failure", type=s["result"], message=clean(s["reason"]))
                    body = []
                    last = next((c["outcomes"] for c in s.get("checks") or [] if c["attempt"] == s.get("attempt")), [])   # the attempt the result comes from
                    for o in last:
                        if o["result"] != "pass" and not o["diagnostic"] and o.get("rule"):
                            counts = " [%d of %d lines matched]" % (o["matched"], o["window"]) if o.get("matched") is not None and o.get("window") is not None else ""
                            counts += " [%s]" % unchecked_text(o) if o.get("unchecked") else ""
                            body.append("check %d (%s): %s%s%s" % (o["index"], o["result"], o["rule"], counts, " - " + o["why"] if o.get("why") else ""))
                            if o.get("observed") is not None:
                                body.append("  saw: %s" % o["observed"])
                            body.extend("  line %d%s%s" % (h["n"], ": " + h["line"] if h.get("line") is not None else "", " (value %s)" % h["value"] if h.get("value") is not None else "") for h in o.get("hits", []))
                    f.text = clean("\n".join(body + (s.get("stacks") or [])) or s["reason"])
                elif s["result"] == "skipped":
                    ET.SubElement(case, "skipped", message=clean(s["reason"]))
                else:
                    out = (["partial: " + s["reason"]] if s["result"] == "partial" else [])
                    for p in s.get("attemptStacks") or []:   # a failure that a later attempt recovered
                        out.extend("recovered failure, attempt %s, error %s" % (p["attempt"], t) for t in p["stacks"])
                    if out:
                        ET.SubElement(case, "system-out").text = clean("\n".join(out))
    ET.indent(root)
    return '<?xml version="1.0" encoding="UTF-8"?>\n' + ET.tostring(root, encoding="unicode") + "\n"

# ---------------------------------------------------------------- status of the evidence folder

def age(sec):
    if sec is None:
        return "?"
    sec = max(0, int(sec))
    for n, u in ((86400, "d"), (3600, "h"), (60, "m")):
        if sec >= n:
            return "%d%s" % (sec // n, u)
    return "%ds" % sec

def status_data(dest, now=None):
    """What the evidence folder holds, one row per run at its newest readable revision, and what is wrong with it.
    Sizes are estimates: the saved run, written compact, against the 2 MB limit of an export."""
    now = time.time() if now is None else now
    rows, problems = [], []
    runs_dir = os.path.join(dest, "runs")
    if not os.path.isdir(runs_dir) or not glob.glob(os.path.join(runs_dir, "*", "r*.json")):
        problems.append("no run revisions under %s: run 'ct.py collect' or 'import-results' first" % runs_dir)
    for rp in sorted(glob.glob(os.path.join(runs_dir, "*"))):
        rid, good, bad = os.path.basename(rp), None, []
        files = rev_files(rp)
        for (_, revision), names in revision_aliases(rp, files):
            problems.append(f"run {rid} revision {revision} has conflicting copies ({names})")
        for p in files:
            try:
                good = (p, read_revision(p))
            except (ValueError, OSError) as e:
                bad.append((os.path.basename(p), " ".join(str(e).split())))
        for b, why in bad:
            problems.append("run %s: %s is unreadable (%s)%s" % (rid, b, why, "; showing the newest readable revision" if good else ""))
        if not good:
            continue
        r = good[1]
        ms = run_model(rid, r)
        c = ms["counts"]
        eligible = [s for s in ms["steps"] if s["verdict"] not in ("deselected", "inapplicable")]
        resolved = sum(1 for s in eligible if s["verdict"] in ("pass", "partial", "fail", "skip"))
        size = len(json.dumps(export_form(r), separators=(",", ":"), ensure_ascii=False).encode("utf-8"))
        rows.append({"runId": rid, "revision": r.get("revision"), "revisions": len(files), "plan": r.get("planTitle"), "character": r.get("character"),
                     "resolved": resolved, "eligible": len(eligible), "pass": c.get("pass", 0) + c.get("partial", 0), "fail": c.get("fail", 0),
                     "unverified": c.get("unverified", 0), "open": sum(1 for s in eligible if s["verdict"] in ("pending", "unverified")),
                     "ageSeconds": (now - (r.get("updated") or r.get("started"))) if isinstance(r.get("updated") or r.get("started"), (int, float)) else None,
                     "sizeEstimate": size, "sizeLimit": MAX_INFLATED, "finished": finished(r), "unreadableRevisions": [b for b, _ in bad],
                     "formatRev": r.get("formatRev"), "writerVersion": r.get("writerVersion")})
        if size > MAX_INFLATED * 0.8:
            problems.append("run %s: about %d of %d bytes: close to the export limit" % (rid, size, MAX_INFLATED))
    try:
        refused = load_refused(dest)
    except ValueError as exc:
        problems.append(str(exc))
        refused = {}
    for rid, info in sorted(refused.items()):
        problems.append("run %s: not stored, %s" % (rid, info.get("reason", "format not readable")))
    log = os.path.join(dest, "problems.log")
    if os.path.exists(log):
        with open(log, encoding="utf-8") as fh:
            problems += ["collect: " + ln for ln in fh.read().splitlines() if ln]
    extra = {"savedVariables": len(glob.glob(os.path.join(dest, "sv", "*.lua"))), "errorFiles": len(glob.glob(os.path.join(dest, "errors", "*.json")))}
    return rows, problems, extra

def find_run(runs, name):
    """The run id that name is, or the only run id that contains it. Raises ValueError with the choices otherwise."""
    if name in runs:
        return name
    near = sorted(r for r in runs if name in r)
    if len(near) == 1:
        return near[0]
    if not runs:
        raise ValueError("no runs collected yet")
    if near:
        raise ValueError("%r matches %d runs: %s" % (name, len(near), ", ".join(near)))
    raise ValueError("no run %r; runs: %s" % (name, ", ".join(sorted(runs))))

def show_text(runs, dest, name, step=None):
    rid = find_run(runs, name)
    if step and step not in step_ids(runs[rid]):
        raise ValueError("run %s has no step %r; steps: %s" % (rid, step, ", ".join(step_ids(runs[rid]))))
    return report_text({rid: runs[rid]}, dest, True, step=step)

# ---------------------------------------------------------------- compare runs

OK_RESULTS = ("pass", "partial")

def plan_store(dest):
    """{digest: plan} from the CheckThat saved variables that collect copied to dest/sv. A file that cannot be read adds nothing."""
    store = {}
    for p in sorted(glob.glob(os.path.join(dest, "sv", "*CheckThat*.lua"))):   # collect prefixes the name with the folder it came from
        try:
            db = sv_json(p).get("CheckThatDB")
        except (OSError, ValueError, RecursionError):
            continue
        g = db.get("global") if isinstance(db, dict) else None
        ps = (g.get("planStore") if isinstance(g, dict) else None) or (db.get("planStore") if isinstance(db, dict) else None)   # AceDB keeps it under global
        for digest, plan in (ps.items() if isinstance(ps, dict) else []):
            store.setdefault(digest, plan)
    return store

def step_prints(store, digest, ignore_id=False):
    """{step id: fingerprint} of the stored plan with this digest, or None when the plan is not stored. The fingerprint is a hash of the whole step."""
    plan = store.get(digest) if digest is not None else None
    if not isinstance(plan, dict):
        return None
    out = {}
    for sec in plan.get("sections") or []:
        for st in (sec.get("steps") or []) if isinstance(sec, dict) else []:
            if isinstance(st, dict) and isinstance(st.get("id"), str):
                body = {k: v for k, v in st.items() if k != "id"} if ignore_id else st
                out[st["id"]] = hashlib.sha1(canonical(body).encode("utf-8")).hexdigest()[:12]
    return out

def same_step(ra, rb, sid, store):
    """True when the step is the same plan step in both runs, False when its fingerprint changed, None when that cannot be told.
    The same plan digest means the same steps. Otherwise both stored plans must name the step: a missing one is never guessed."""
    da, db = ra.get("planDigest"), rb.get("planDigest")
    if da is not None and da == db:
        return True
    pa, pb = step_prints(store, da), step_prints(store, db)
    fa, fb = (pa or {}).get(sid), (pb or {}).get(sid)
    return None if fa is None or fb is None else fa == fb

def missing_plans(runs, store):
    return sorted({r.get("planDigest") or "(none)" for r in runs if step_prints(store, r.get("planDigest")) is None})

def diff_label(x, y):
    if x in OK_RESULTS:
        return "unchanged" if y in OK_RESULTS else ("regressed" if y == "fail" else "newly-unverified")
    return "fixed" if y in OK_RESULTS else "still-failing"

DIFF_ORDER = ("regressed", "newly-unverified", "still-failing", "fixed", "not-comparable", "added", "removed")

def run_head(rid, r):
    return {"runId": rid, "addon": r.get("addon"), "plan": r.get("planTitle"), "planDigest": r.get("planDigest"), "client": r.get("client"),
            "build": r.get("build"), "character": r.get("character"), "writerVersion": r.get("writerVersion"),
            "targetVersion": r.get("targetVersion")}

def diff_data(ida, ra, idb, rb, store):
    """Both runs through run_model (a pass with contradicting evidence is a fail), then one label for each step id."""
    sa = {s["id"]: s for s in run_model(ida, ra)["steps"]}
    sb = {s["id"]: s for s in run_model(idb, rb)["steps"]}
    rows, unknown = [], False
    for sid in list(sa) + [i for i in sb if i not in sa]:
        x, y = sa.get(sid), sb.get(sid)
        row = {"id": sid, "a": x and x["result"], "b": y and y["result"], "label": None, "reason": "", "macroStale": [x["macroStale"] if x else 0, y["macroStale"] if y else 0]}
        if y is None:
            row["label"] = "removed"
        elif x is None:
            row["label"] = "added"
        elif "skipped" in (x["result"], y["result"]):
            row["label"], row["reason"] = "not-comparable", "A: %s; B: %s" % (x["reason"] if x["result"] == "skipped" else x["result"], y["reason"] if y["result"] == "skipped" else y["result"])
        else:
            same = same_step(ra, rb, sid, store)
            if same is None:
                row["label"], row["reason"], unknown = "not-comparable", "the plan changed and its steps are not stored", True
            elif not same:
                row["label"], row["reason"] = "not-comparable", "the step changed in the plan"
            else:
                row["label"] = diff_label(x["result"], y["result"])
        rows.append(row)
    warnings = []
    if unknown:
        warnings.append("plan changed and no stored plan for digest %s: collect the saved variables of the machine that ran it" % ", ".join(missing_plans([ra, rb], store)))
    pa, pb = step_prints(store, ra.get("planDigest"), True), step_prints(store, rb.get("planDigest"), True)
    if pa and pb:  # a step that kept its text but changed its id splits its history: say so
        gone = {r["id"]: r for r in rows if r["label"] == "removed"}
        news = [r for r in rows if r["label"] == "added"]
        count = lambda prints, ids, fp: sum(1 for i in ids if prints.get(i) == fp)
        for new in news:
            fp = pb.get(new["id"])
            old = next((i for i in gone if pa.get(i) is not None and pa[i] == fp), None)
            # only a one-to-one match is a rename: steps with identical bodies cannot be told apart
            if old and count(pa, gone, fp) == 1 and count(pb, [n["id"] for n in news], fp) == 1:
                gone[old]["reason"], new["reason"] = "renamed to " + new["id"], "renamed from " + old
                warnings.append("step id %s is now %s with the same text: its history is split. Keep a step's id when you edit the plan" % (old, new["id"]))
    counts = {}
    for row in rows:
        counts[row["label"]] = counts.get(row["label"], 0) + 1
    return {"a": run_head(ida, ra), "b": run_head(idb, rb), "planChanged": ra.get("planDigest") != rb.get("planDigest"),
            "counts": counts, "steps": rows, "warnings": warnings}

def head_text(tag, h):
    return "%s: %s  client %s, build %s, character %s, plan %s, writer %s, tested addon %s" % (tag, h["runId"], h["client"] or "?", h["build"] or "?", h["character"] or "?",
                                                                       h["planDigest"] or "?", h["writerVersion"] or "?", h["targetVersion"] or "?")

def diff_text(d):
    lines = ["# Diff", head_text("A", d["a"]), head_text("B", d["b"])]
    if d["planChanged"]:
        lines.append("plan changed")
    lines.append("summary: " + (", ".join("%d %s" % (d["counts"][k], k) for k in DIFF_ORDER + ("unchanged",) if k in d["counts"]) or "no steps"))
    for k in DIFF_ORDER:
        rows = [r for r in d["steps"] if r["label"] == k]
        if rows:
            lines += ["", "## " + k]
            lines += ["- %s: %s -> %s%s" % (r["id"], r["a"] or "-", r["b"] or "-", " (%s)" % r["reason"] if r["reason"] else "") for r in rows]
    stale = [r for r in d["steps"] if any(r["macroStale"])]
    if stale:
        lines += ["", "## stale macro presses"] + ["- %s: %d -> %d" % (r["id"], *r["macroStale"]) for r in stale]
    return "\n".join(lines)

def finished(r, plan=None):
    """Explicit closure or a result on every selected card. Outcomes still need verification."""
    if r.get("endedAt") is not None:
        return _pos(r["endedAt"])
    steps = r.get("steps") or {}
    character_skips = {sid for sid, rec in steps.items()
                       if rec.get("verdict") == "inapplicable" and isinstance(rec.get("unmet"), str) and rec["unmet"]}
    active = {sid for sid, rec in steps.items() if rec.get("verdict") not in ("deselected", "inapplicable")}
    if any(steps[sid].get("verdict") not in ("pass", "partial", "fail", "skip") for sid in active):
        return False
    active |= character_skips
    if not active:
        return False
    if "order" in r and (len(active) != len(r["order"]) or active != set(r["order"])):
        return False
    if plan:
        categories = step_categories(plan)
        conflicts = saved_order_conflicts(r, {sid: i for i, sid in enumerate(categories)})
        if any(selection_conflict(r, sid, categories.get(sid), conflicts) for sid in active):
            return False
        for sec in plan["sections"]:
            for step in sec["steps"]:
                if step.get("clients") and r.get("client") not in step["clients"]:
                    continue
                sid = step["id"]
                if "selected" in r and not r["selected"].get(categories[sid]):
                    continue
                if sid not in active:
                    return False
    return True

CELL = {"pass": "P", "partial": "p", "fail": "F", "unverified": "U", "skipped": "-"}

def trend_data(runs, store, addon=None, title=None, by=None, last=None, include_open=False):
    """One table for each addon and plan title: a row for each step, a column for each run (oldest first), judged against the newest run's plan.
    Cells: P pass, p partial, F fail, U unverified, - not run here, ~ the step changed in the plan, ? it cannot be told, blank the run has no such step."""
    groups, warnings = {}, []
    for rid, r in runs.items():
        if (addon and r.get("addon") != addon) or (title and r.get("planTitle") != title):
            continue
        if finished(r) or include_open:
            groups.setdefault((r.get("addon"), r.get("planTitle")), []).append((rid, r))
    out = []
    for (ad, ti), members in sorted(groups.items(), key=lambda kv: tuple(str(x) for x in kv[0])):
        members.sort(key=lambda m: (m[1].get("started") or 0, m[0]))
        members = members[-last:] if last else members
        ref = members[-1][1]
        models = [{s["id"]: s for s in run_model(rid, r)["steps"]} for rid, r in members]
        ids = list(step_ids(ref)) + sorted({i for m in models for i in m} - set(step_ids(ref)))
        rows, unknown = [], False
        for sid in ids:
            cells = []
            for (rid, r), m in zip(members, models):
                s = m.get(sid)
                if s is None:
                    cells.append(" ")
                    continue
                same = same_step(r, ref, sid, store) if s["result"] != "skipped" else True
                unknown = unknown or same is None
                cells.append(CELL[s["result"]] if same else ("~" if same is False else "?"))
            seen = {c for c in cells if c in "PpFU"}
            rows.append({"id": sid, "cells": cells, "flaky": bool(seen & set("Pp")) and bool(seen & set("FU"))})
        if unknown:
            warnings.append("%s / %s: plan changed and no stored plan for digest %s: marked ?" % (ad, ti, ", ".join(missing_plans([r for _, r in members], store))))
        out.append({"addon": ad, "plan": ti, "runs": [dict(run_head(rid, r), label=r.get(by_key(by)) if by else None, open=not finished(r)) for rid, r in members], "steps": rows})
    return {"groups": out, "warnings": warnings}

def by_key(by):
    return {"client": "client", "character": "character", "build": "build", "version": "writerVersion", "target": "targetVersion"}[by]

def trend_text(t):
    lines = []
    for g in t["groups"]:
        n = len(g["runs"])
        wc = len(str(n))
        lines += ["# %s / %s" % (g["addon"], g["plan"]), ""]
        for i, h in enumerate(g["runs"], 1):
            lines.append("%d  %s%s%s" % (i, h["runId"], "" if h["label"] is None else "  " + str(h["label"]), "  (open)" if h["open"] else ""))
        w = max([len(s["id"]) for s in g["steps"]] + [4])
        lines += ["", "%s  %s  flaky" % ("step".ljust(w), " ".join(str(i).rjust(wc) for i in range(1, n + 1)))]
        lines += ["%s  %s  %s" % (s["id"].ljust(w), " ".join(c.rjust(wc) for c in s["cells"]), "flaky" if s["flaky"] else "") for s in g["steps"]]
        lines.append("")
    lines.append("P pass, p partial, F fail, U unverified, - not run, ~ step changed in the plan, ? cannot be told")
    return "\n".join(lines)

def left_out(skipped):
    return ["%s: %s (%s)" % (rid, f, why) for rid, f, why in sorted(skipped)]


def status_watch(dest, interval, sleep=time.sleep, rounds=None, out=print, tty=False):
    """Print status again every interval seconds until Ctrl-C (or rounds). Returns the last exit code."""
    code, n = 0, 0
    try:
        while rounds is None or n < rounds:
            rows, problems, extra = status_data(dest)
            code = 1 if problems else 0
            out(("\033[2J\033[H" if tty else "--- %s\n" % time.strftime("%H:%M:%S")) + status_text(rows, problems, extra, dest))
            n += 1
            if rounds is None or n < rounds:
                sleep(interval)
    except KeyboardInterrupt:
        pass
    return code

def status_text(rows, problems, extra, dest):
    out = ["evidence: %s (%d saved-variable copies, %d error files)" % (dest, extra["savedVariables"], extra["errorFiles"]), ""]
    if rows:
        head = ("run", "rev", "done", "fail", "unver", "open", "age", "size~")
        body = [(r["runId"], str(r["revision"]), "%d/%d" % (r["resolved"], r["eligible"]), str(r["fail"]), str(r["unverified"]), str(r["open"]),
                 age(r["ageSeconds"]), "%d%%" % (100 * r["sizeEstimate"] // r["sizeLimit"])) for r in rows]
        w = [max(len(x[i]) for x in [head] + body) for i in range(len(head))]
        out += ["  ".join(c.ljust(w[i]) for i, c in enumerate(row)).rstrip() for row in [head] + body]
    out.append("")
    out += ["problem: " + p for p in problems] or ["no problems: every revision is readable and none conflicts"]
    out.append("test results are not judged here: 'ct.py report --strict' fails on a failed or unverified step")
    return "\n".join(out)

# ---------------------------------------------------------------- CLI

# --- coverage: which commands, settings and requirements the plans touch (docs/authoring-plans.md) ---
SLASH_CMD = re.compile(r'\bcmd\s*==\s*"(\w+)"')
WIDGETS = "toggle|range|select|multiselect|input|color|keybinding"
SETTING_LITERAL = re.compile(r'(?:\["([^"\n]+)"\]|\b([A-Za-z_]\w*))\s*=\s*\{[^{}]*?\btype\s*=\s*"(?:%s)"' % WIDGETS)
SETTING_CALL = re.compile(r'\w+\(\s*[\w.]+\s*,\s*"([^"\n]+)"\s*,\s*\{\s*type\s*=\s*"(?:%s)"' % WIDGETS)
SETTING_KEYS = re.compile(r'\["([A-Za-z][\w-]*(?:\.[\w-]+)+)"\]\s*=\s*\{')

def lua_files(src):
    for root, dirs, files in os.walk(src):
        dirs[:] = sorted(d for d in dirs if d not in ("Libs", "Locales"))
        for f in sorted(files):
            if f.endswith(".lua"):
                yield os.path.join(root, f)

def toc_lua_files(src):
    """The Lua files the addon's TOC files list, in order, following Script and Include entries of the XML files they list (embeds.xml).
    A file that does not exist is skipped, and so is anything under Libs. Paths use / or \\ ."""
    seen, out = set(), []
    def add(path):
        path = os.path.normpath(path.strip().replace("\\", "/"))
        if path in seen or not os.path.isfile(path):
            return
        seen.add(path)
        if "libs" in [x.lower() for x in os.path.relpath(path, src).split(os.sep)]:
            return
        if path.lower().endswith(".lua"):
            out.append(path)
        elif path.lower().endswith(".xml"):
            with open(path, encoding="utf-8", errors="replace") as f:
                text = re.sub(r"<!--.*?-->", "", f.read(), flags=re.S)
            for m in re.finditer(r'<(?:Script|Include)\b[^>]*?\bfile\s*=\s*"([^"]+)"', text, re.I):
                add(os.path.join(os.path.dirname(path), m.group(1)))
    for root, dirs, files in os.walk(src):
        dirs[:] = sorted(d for d in dirs if d.lower() != "libs")
        for f in sorted(files):
            if f.lower().endswith(".toc"):
                with open(os.path.join(root, f), encoding="utf-8", errors="replace") as h:
                    for line in h:
                        line = line.strip()
                        if line and not line.startswith("#") and line.lower().endswith((".lua", ".xml")):
                            add(os.path.join(root, line))
    return out

def registered_commands(text):
    """Literal first words compared with the first argument of inline slash handlers."""
    if "SlashCmdList" not in text:
        return
    from corpus_scan import lex_lua
    code, strings = lex_lua(text)
    handler = re.compile(r'\bSlashCmdList\s*(?:\.\s*\w+|\[\s*"\x00\d+"\s*\])\s*=\s*function\s*\(\s*(\w+)\s*[,)]')
    for match in handler.finditer(code):
        tokens = re.compile(r'\b' + re.escape(match[1]) + r'\s*==\s*"\x00(\d+)"|\w+|\S')
        blocks = []
        previous = None
        for token in tokens.finditer(code, match.end()):
            word = token[0]
            if word in ("function", "if", "do", "repeat"):
                blocks.append(word)
            elif word in ("end", "until"):
                if not blocks:
                    break
                blocks.pop()
            elif token[1] and previous not in (".", ":") and "function" not in blocks:
                first = re.fullmatch(r"(\w+)(?:\s+.*)?", strings[int(token[1])])
                if first:
                    yield first[1]
            previous = word

def slash_commands(src):
    """Scan legacy cmd dispatch and registered inline handlers in slash and TOC files."""
    out = set()
    paths = [p for p in lua_files(src) if os.path.basename(p).startswith("Slash")] + toc_lua_files(src)
    for p in dict.fromkeys(paths):
        with open(p, encoding="utf-8", errors="replace") as f:
            text = f.read()
            out.update(SLASH_CMD.findall(text))
            out.update(registered_commands(text))
    return sorted(out)

def setting_keys(src):
    """Setting keys an addon declares: AceConfig widgets (key = { type = "toggle" ... } or add(group, "key", { type = "toggle" ...)
    and dotted keys of a Settings*.lua table (["card.scale"] = {)."""
    out = set()
    for p in lua_files(src):
        with open(p, encoding="utf-8", errors="replace") as f:
            text = f.read()
        out.update(a or b for a, b in SETTING_LITERAL.findall(text))
        out.update(SETTING_CALL.findall(text))
        if os.path.basename(p).startswith("Settings"):
            out.update(SETTING_KEYS.findall(text))
    return sorted(out)

CMD_AT = re.compile(r"(?<![\w/])(/[A-Za-z]+)(?=[\s.,;:)]|$)(.*)")

def step_touches(plan):
    """[(step id, covers, commands [(subcommand, rest of the line)], fact and state names)] for each step of the expanded plan."""
    plan = expand_cases(plan)
    macros = {m["id"]: m["text"] for m in plan.get("macros", [])}
    aliases = set(SLASH.get(plan["addon"], [])) | plan_commands(plan)
    out = []
    for sec in plan["sections"]:
        for st in sec["steps"]:
            act = st["action"]
            texts = [joined(act.get("text")), sec.get("setup", ""), st.get("setup", ""), st.get("cleanup", "")] + list(act.get("commands", []))
            if act.get("kind") == "secure-macro":
                texts.append(macros.get(act.get("macro"), ""))
            cmds = []
            for t in texts:
                for line in re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "\n", t or "").split("\n"):
                    for m in CMD_AT.finditer(line):
                        if m.group(1).lower() in aliases:
                            w = m.group(2).split()
                            cmds.append((w[0].lower().strip(".,;:)") if w else "", m.group(2)))
            names = [a.get(k) for a in st.get("assertions", []) for k in ("key", "name", "path") if a.get("kind") in ("fact", "state") and a.get(k)]
            out.append((st["id"], list(sec.get("covers", [])) + list(st.get("covers", [])), cmds, names))
    return out

TEST_COVERS = re.compile(r"^\s*--\s*covers:\s*(.+?)\s*(?:\s--.*)?$")

def test_covers(tests_dir):
    """{requirement name: ["file.lua:line", ...] (paths relative to tests_dir)} from `-- covers: <Requirement name>` comments in the unit test files (*.lua) under
    tests_dir. One name per comment. Folders named fixtures are skipped."""
    out = {}
    for root, dirs, files in os.walk(tests_dir):
        dirs[:] = sorted(d for d in dirs if d != "fixtures")
        for fn in sorted(files):
            if not fn.endswith(".lua"):
                continue
            path = os.path.join(root, fn)
            with open(path, encoding="utf-8", errors="replace") as f:
                for n, line in enumerate(f, 1):
                    m = TEST_COVERS.match(line)
                    if m:
                        out.setdefault(m.group(1), []).append("%s:%d" % (os.path.relpath(path, tests_dir).replace(os.sep, "/"), n))
    return out

def registry_setting_keys(src):
    """(keys, tables, toc, error): the setting keys of the options tables the addon registers with AceConfigRegistry-3.0 once its TOC
    is loaded under the fake client (tools/dump_options.lua), how many tables that was, and the TOC it read. error is a short text
    (and keys is empty) when the addon has no TOC here, the run fails or times out, or luajit is missing. It runs the addon's Lua:
    use addons you trust."""
    tocs = sorted(glob.glob(os.path.join(src, "*.toc")))
    if not tocs or not os.path.exists(os.path.join(ROOT, "tools", "dump_options.lua")):
        return [], 0, None, "the addon folder has no TOC"
    toc = next((t for t in tocs if t.endswith("_Vanilla.toc")), tocs[0])
    name = os.path.basename(toc)
    try:
        r = run_luajit([os.path.join(ROOT, "tools", "dump_options.lua"), os.path.abspath(toc)], ROOT, timeout=60)
    except subprocess.TimeoutExpired:
        return [], 0, name, "loading %s took over 60 seconds" % name
    except ValueError as e:
        return [], 0, name, str(e)
    try:
        got = json.loads(r.stdout)
    except ValueError:
        got = None
    if r.returncode != 0 or not isinstance(got, dict) or not isinstance(got.get("keys"), list):
        why = (r.stderr or r.stdout).strip().splitlines()
        return [], 0, name, "loading %s failed%s" % (name, ": " + why[0][:120] if why else "")
    return sorted(str(k) for k in got["keys"]), int(got.get("tables") or 0), name, None

def coverage_data(plans, src, specs=None, runs=None, tests=None, harness=False):
    """Every subcommand, setting key and requirement name with the ids of the steps that cover it. runs ({id: run}, or None) adds a result:
    passed (a covering step passed), failed (one failed or is unverified), never-run. tests ({name: locations} from test_covers, or None)
    adds "tests" to each requirement, the names no spec has ("unknownTests") and the counts by tests, plans, both and neither ("testCounts")."""
    addons = {p["addon"] for p in plans}
    if len(addons) != 1:
        raise ValueError("the plans belong to %d addons (%s); give the plans of one addon" % (len(addons), ", ".join(sorted(addons))))
    if not SLASH.get(plans[0]["addon"]) and not any(p.get("commands") for p in plans):
        raise ValueError("unknown addon %s: no slash aliases known; list its command prefixes in the plan's commands" % plans[0]["addon"])
    cmds = slash_commands(src)
    if not cmds:
        raise ValueError("no subcommand found in %s: looked for cmd comparisons and inline SlashCmdList handlers in Slash*.lua files and in the Lua files its TOC lists" % src)
    keys, settings_source = setting_keys(src), None
    if harness:
        reg_keys, tables, toc_name, err = registry_setting_keys(src)
        if reg_keys:  # the registry may hold only the tables made at load: the source scan still adds what it finds
            keys = sorted(set(reg_keys) | set(keys))
            settings_source = "registry (%d table%s, %s) and the source" % (tables, "" if tables == 1 else "s", toc_name)
        else:
            settings_source = "source (%s)" % (err or "the options registry was empty after %s loaded" % toc_name)
    reqs = sorted(requirement_names(specs)) if specs else None
    cover = {"commands": {c: [] for c in cmds}, "settings": {k: [] for k in keys}, "requirements": {r: [] for r in reqs or []}}
    ok = {}
    notes = []
    for i, plan in enumerate(plans):
        res = {}
        if runs is not None:
            fin = [(r.get("started") or 0, rid) for rid, r in runs.items() if r.get("addon") == plan["addon"] and r.get("planTitle") == plan["title"] and finished(r)]
            if fin:
                rid = max(fin)[1]
                res = {s["id"]: s["result"] for s in run_model(rid, runs[rid])["steps"]}
                notes.append("%s: run %s" % (plan["title"], rid))
            else:
                notes.append("%s: no finished run" % plan["title"])
        for sid, covers, cm, names in step_touches(plan):
            ok[(i, sid)] = res.get(sid)
            def add(kind, name):
                if (i, sid) not in cover[kind][name]:
                    cover[kind][name].append((i, sid))
            for sub, rest in cm:
                if sub in cover["commands"]:
                    add("commands", sub)
                for k in cover["settings"]:
                    if re.search(r"(?<![\w.-])%s(?![\w-]|\.\w)" % re.escape(k), rest):
                        add("settings", k)
            for k in cover["settings"]:
                if any(n == k or n.endswith("." + k) for n in names):
                    add("settings", k)
            for r in covers:
                if r in cover["requirements"]:
                    add("requirements", r)
    def result(steps):
        if runs is None or not steps:
            return None
        got = [ok.get(s) for s in steps]
        return "passed" if any(g in OK_RESULTS for g in got) else ("failed" if any(g in ("fail", "unverified") for g in got) else "never-run")
    out = {"addon": plans[0]["addon"], "plans": [p["title"] for p in plans], "evidence": runs is not None, "notes": notes}
    if settings_source:
        out["settingsSource"] = settings_source
    for kind, items in cover.items():
        if kind == "requirements" and reqs is None:
            continue
        out[kind] = [{"name": n, "steps": [s for _, s in v], "result": result(v)} for n, v in items.items()]
    if tests is not None and reqs is not None:
        for r in out["requirements"]:
            r["tests"] = list(tests.get(r["name"], []))
        out["unknownTests"] = sorted(n for n in tests if n not in cover["requirements"])
        both = [r["name"] for r in out["requirements"] if r["tests"] and r["steps"]]
        out["testCounts"] = {"tests": sum(1 for r in out["requirements"] if r["tests"]), "plans": sum(1 for r in out["requirements"] if r["steps"]),
                             "both": len(both), "neither": sum(1 for r in out["requirements"] if not r["tests"] and not r["steps"]), "total": len(out["requirements"])}
        out["testAndPlan"] = both
    return out

def coverage_text(d):
    lines = ["Coverage of %s by %s" % (d["addon"], ", ".join(d["plans"]))] + ["evidence: " + n for n in d["notes"]]
    if d.get("settingsSource"):
        lines.append("settings read from: " + d["settingsSource"])
    for kind in ("commands", "settings", "requirements"):
        if kind not in d:
            continue
        items = d[kind]
        used = [i for i in items if i["steps"]]
        lines += ["", "%s: %d of %d covered" % (kind, len(used), len(items))]
        for i in used:
            lines.append("  covered  %s  %s%s%s" % (i["name"], ", ".join(i["steps"]), "  [%s]" % i["result"] if i["result"] else "", "  tests: " + ", ".join(i["tests"]) if i.get("tests") else ""))
        for i in items:
            if not i["steps"]:
                lines.append("  %s %s%s" % ("tests   " if i.get("tests") else "unused  ", i["name"], "  " + ", ".join(i["tests"]) if i.get("tests") else ""))
        if kind == "requirements" and "testCounts" in d:
            c = d["testCounts"]
            lines.append("  by unit tests %d, by plans %d, by both %d, by neither %d (of %d)" % (c["tests"], c["plans"], c["both"], c["neither"], c["total"]))
            for n in d["testAndPlan"]:
                lines.append("  in both, a plan step may repeat a unit test: %s" % n)
            for n in d["unknownTests"]:
                lines.append("  unknown requirement named by a test: %s" % n)
    return "\n".join(lines)


def load_env(paths=None):
    """Fill unset environment variables from KEY=VALUE files. Earlier files win; real variables and flags win over all."""
    for p in paths or [os.environ.get("CT_ENV"), os.path.join(os.getcwd(), ".ct.env"), os.path.expanduser("~/.checkthat.env")]:
        if not p or not os.path.isfile(p):
            continue
        with open(p, encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                key, val = line.split("=", 1)
                key = key.strip()
                if key.startswith("export "):
                    key = key[7:].strip()
                val = val.strip().strip("\"'")
                if key:
                    os.environ.setdefault(key, os.path.expanduser(val))


def installed_dest_warning(a):
    """A warning when a command uses the default evidence folder of an installed bundle, which an update replaces; else None."""
    if a.cmd == "verify-addon" and a.offline_only:
        return None
    uses = {"verify-addon", "collect", "status", "report", "import-results", "show", "browse", "diff", "trend", "drift"}
    if not (a.cmd in uses or (a.cmd == "replay" and a.run) or (a.cmd == "coverage" and a.evidence)):
        return None
    if getattr(a, "dest", None) != os.path.join(ROOT, "evidence") or os.path.exists(os.path.join(ROOT, ".git")):
        return None
    return "warning: these tools are an installed copy, and an update replaces its evidence folder (%s). Pass --dest with a folder of your own to keep the evidence" % a.dest

STARTER_TEST = """-- Starter test from ct init. The word ct.test is what makes ct test run this file.
-- The fake client loads the addon and logs in before the test starts.
local ct = ...

ct.test("loads, logs in and runs without errors", function(ctx)
    ctx.advance(1)
    ctx.assertClean({ allowTaint = true })
end)
"""

# ct --help lists the commands an addon author needs first and the maintainer tools last.
AUTHOR_COMMANDS = ("init", "test", "check", "validate", "compile", "check-plan", "verify-addon", "collect", "report")

def grouped_help(sub):
    helps = {c.dest: c.help or "" for c in sub._choices_actions}
    other = [n for n in sub.choices if n not in AUTHOR_COMMANDS and n not in MAINTAINER_COMMANDS]
    out = ["usage: ct COMMAND ...", "", "Run ct COMMAND --help for the options of one command."]
    for title, names in (("Commands for addon authors", AUTHOR_COMMANDS), ("More commands", other), ("Maintainer commands", MAINTAINER_COMMANDS)):
        out += ["", title + ":"]
        for n in (n for n in names if n in sub.choices):
            out.append(textwrap.fill(helps.get(n, ""), 100, initial_indent="  %-15s " % n, subsequent_indent=" " * 18,
                                     break_on_hyphens=False, break_long_words=False) if helps.get(n) else "  " + n)
    return "\n".join(out) + "\n"

def pkgmeta_externals(folder):
    """The folders that the externals block of .pkgmeta fills, relative to the addon folder. Reads the file as data."""
    for base, prefix in ((folder, ""), (os.path.dirname(folder), os.path.basename(folder) + "/")):
        path = os.path.join(base, ".pkgmeta")
        if not os.path.isfile(path):
            continue
        out, inside, indent = [], False, None
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                if not line.strip() or line.lstrip().startswith("#"):
                    continue
                if not line[0].isspace():
                    inside, indent = line.split(":")[0].strip() == "externals", None
                    continue
                m = inside and re.match(r"(\s+)([^:]+?)\s*:", line)
                if m and indent in (None, len(m.group(1))):
                    indent = len(m.group(1))
                    key = m.group(2).strip("\"'").replace("\\", "/").strip("/")
                    if key.startswith(prefix):
                        out.append(key[len(prefix):])
        return out
    return []

def unfetched_externals(folder):
    """The .pkgmeta externals that are not on disk: a folder that is absent or empty, or one that holds a file a TOC or XML
    file names and that is absent."""
    externals = pkgmeta_externals(folder)
    if not externals:
        return []
    missing, seen = set(), set()
    def add(rel):
        rel = os.path.normpath(rel.replace("\\", "/")).replace(os.sep, "/")
        if rel in seen:
            return
        seen.add(rel)
        path = os.path.join(folder, rel)
        if not os.path.isfile(path):
            missing.add(rel.lower())
        elif rel.lower().endswith(".xml"):
            with open(path, encoding="utf-8", errors="replace") as f:
                text = re.sub(r"<!--.*?-->", "", f.read(), flags=re.S)
            for m in re.finditer(r'<(?:Script|Include)\b[^>]*?\bfile\s*=\s*"([^"]+)"', text, re.I):
                add(os.path.join(os.path.dirname(rel), m.group(1).replace("\\", "/")))
    for name in os.listdir(folder):
        if name.lower().endswith(".toc"):
            with open(os.path.join(folder, name), encoding="utf-8-sig", errors="replace") as f:
                for line in f:
                    line = line.strip()
                    if not line.startswith("#") and line.lower().endswith((".lua", ".xml")):
                        add(line)
    def absent(key):
        path = os.path.join(folder, key)
        return not os.path.exists(path) or (os.path.isdir(path) and not os.listdir(path))
    return [k for k in externals if absent(k) or any(m == k.lower() or m.startswith(k.lower() + "/") for m in missing)]

def explain_missing_libraries(folder, results):
    """Lead each load or library failure with the externals that git did not fetch."""
    bad = [r for r in results if not r["ok"] and re.search(r"did not load|LibStub|[Ll]ibrary", r.get("detail") or "")]
    gone = unfetched_externals(folder) if bad else []
    for r in bad if gone else ():
        r["detail"] = ("Missing libraries: %s. .pkgmeta lists them as externals and git does not fetch externals: "
                       "use a packaged release, or fetch them into those folders. %s" % (", ".join(gone), r["detail"]))

def ct_test_files(tests_dir):
    pat = glob.escape(tests_dir)
    out = []
    for path in set(glob.glob(os.path.join(pat, "test_*.lua")) + glob.glob(os.path.join(pat, "*_test.lua"))):
        if os.path.isfile(path):
            with open(path, encoding="utf-8", errors="replace") as f:
                if CT_TEST_NAMED.search(f.read()):
                    out.append(path)
    return out

def cmd_init(a):
    tests = os.path.join(a.addon, "tests")
    target = os.path.join(tests, "test_smoke.lua")
    try:
        if not os.path.isdir(a.addon) or not addon_tocs(a.addon):
            raise ValueError("%s is not an addon folder: it needs a .toc file with an ## Interface: line for Era or Forever" % a.addon)
        if ct_test_files(tests):
            print("init: %s already has ct tests. Nothing written." % tests)
            print("Next: " + shlex.join(["ct", "test", a.addon]))
            return 0
        os.makedirs(tests, exist_ok=True)
        with open(target, "x", encoding="utf-8") as f:
            f.write(STARTER_TEST)
    except FileExistsError:
        print("error: %s exists and has no ct test. Nothing written." % target, file=sys.stderr)
        return 2
    except (ValueError, OSError) as e:
        print("error:", e, file=sys.stderr)
        return 2
    print("init: wrote " + target, flush=True)
    code = main(["test", a.addon])
    if code:
        print("init: the starter test failed. Fix the first FAIL line, then run: " + shlex.join(["ct", "test", a.addon]))
    else:
        print("init: the addon loads. Next: add tests for your features (docs/addon-tests.md), then run: " + shlex.join(["ct", "check", a.addon]))
    return code

def run_stage(argv):
    """(exit code, output) of one ct command."""
    out = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
        try:
            code = main(argv)
        except SystemExit as e:
            code = e.code if isinstance(e.code, int) else 2
        except Exception as e:  # a stage must end with a verdict, not a traceback
            print("error: %s: %s" % (type(e).__name__, e))
            code = 2
    return code, out.getvalue()

def untested(addon):
    """The clients of the addon that no kept test run has a test for."""
    ran = {r["client"] for folder, got in KEPT or [] if folder == os.path.realpath(addon) for r in got["results"] if r.get("name")}
    return [client for client in addon_tocs(addon) if client not in ran]

def cmd_check(a):
    global KEPT
    if not a.report:
        KEPT = []
        try:
            return run_check(a)
        finally:
            KEPT = None
    import check_report
    review = os.path.join("build", "review.json")
    def written():
        return os.stat(review).st_mtime_ns if os.path.isfile(review) else None
    before = written()
    KEPT = []
    try:
        code = run_check(a)
    finally:
        kept, KEPT = KEPT, None
    ran = getattr(a, "ran", {})  # stage: exit code
    try:
        tocs, plans = addon_tocs(a.addon), []
        if ran.get("validate") == 0:
            for path in a.plans:
                plan = load_yaml(path)
                plans.append((plan, encode(merge_sections(plan)).split("!")[2]))
        tests = {"clients": [], "confidence": {}}
        for folder, got in kept:  # a stage tests changed copies of the addon too. The first run of a client is the plain one.
            if folder == os.path.realpath(a.addon):
                for client, row in confidence_report(got).items():
                    if client not in tests["confidence"]:
                        tests["clients"].append(client)
                        tests["confidence"][client] = row
        fresh = "check-plan" in ran and written() != before  # not the review of an earlier check
        text = check_report.page(a.addon, plans, tocs, tests, check_report.read(review) if fresh else None, latest_runs(a.dest), getattr(a, "stopped", None))
        write_out(a.report, text)
        print("report: " + a.report)
    except (OSError, ValueError) as e:
        print("error: no report: %s" % e, file=sys.stderr)
        return code or 2
    return code

def run_check(a):
    """Run the handoff commands in order and stop at the first that fails. With --strict a missing line or a stage that cannot run fails too."""
    addon, plans = a.addon, a.plans
    scenarios = os.path.join(addon, "tests", "scenarios.json")
    required = os.path.join(a.tests, "scenarios.json") if a.tests else scenarios  # for the test stage: the one beside its tests
    test = ["test", addon] + (["--tests", a.tests] if a.tests else []) + (["--require-scenarios", required] if a.strict and os.path.isfile(required) else [])
    a.visual = a.visual or bool(a.visual_profile)
    a.ran = {}
    visual = (["--visual"] if a.visual else []) + (["--visual-profile", a.visual_profile] if a.visual_profile else [])
    again = ["ct", "check", addon, *plans] + visual + (["--tests", a.tests] if a.tests else []) + (["--strict"] if a.strict else [])

    def stage(name, *commands, skip=None, note=None, need=False):
        """need: with --strict a skip fails (True) or says that the stage does not apply (None)."""
        if skip and need and a.strict:
            print("%-13s failed   %s" % (name, skip), flush=True)
            a.ran[name], a.stopped = 1, name
            print("CHECK FAILED at %s. --strict lets no stage be skipped that applies to this addon." % name)
            print("Next: fix the first error above, then run: " + shlex.join(again))
            return 1
        if skip:
            print("%-13s %-7s  %s" % (name, "n/a" if need is None and a.strict else "skipped", skip), flush=True)
            return 0
        start, outputs = time.monotonic(), []
        for argv in commands:
            code, out = run_stage(argv)
            outputs.append(out)
            if code:
                break
        a.ran[name] = code
        print("%-13s %-7s  %.1fs%s" % (name, "failed" if code else "ok", time.monotonic() - start,
                                       "  " + note(outputs) if note and not code and note(outputs) else ""), flush=True)
        if code:
            print(outputs[-1].rstrip())
            a.stopped = name
            print("CHECK FAILED at %s." % name)
            fixed = again + (["--visual"] if "--visual to verify" in outputs[-1] and not a.visual else [])
            if "run ct init" not in outputs[-1]:
                print("Next: fix the first error above, then run: " + shlex.join(fixed))
        return code

    def test_stage(skip=None):
        code = stage("test", test, skip=skip)
        if code or skip or not a.strict:
            return code
        none = untested(addon)
        return stage("test", skip="no test ran for %s, which the addon has a TOC for" % " and ".join(none), need=True) if none else 0

    if not plans:
        code = test_stage()
        if code:
            return code
        if a.strict:
            print("%-13s n/a      there is no plan" % "plan stages")
        print("CHECK PASSED. There is no plan yet, so nothing was checked for the game.")
        print("Next: write plans/NAME.yaml (docs/authoring-plans.md), then run: " + shlex.join(["ct", "check", addon, "plans/NAME.yaml"]))
        return 0

    builds = [os.path.join("build", os.path.splitext(os.path.basename(p))[0] + ".ct") for p in plans]
    code = stage("validate", *(["validate", p, "--strict", "--addon-src", addon] for p in plans))
    if code:
        return code
    os.makedirs("build", exist_ok=True)
    code = stage("compile", *(["compile", p, "-o", b, "--addon-src", addon] for p, b in zip(plans, builds)))
    if code:
        return code
    def missing(outputs):
        n = sum(int(m) for out in outputs for m in re.findall(r"(\d+) not found", out))
        return "%d log or fact lines not found in the source (see ct lines)" % n if n else ""
    code = stage("lines", *(["lines", p, "--addon-src", addon] + (["--strict"] if a.strict else []) for p in plans), note=missing)
    if code:
        return code
    loaded = [load_yaml(p) for p in plans]
    runs_tests = (not a.tests and os.path.isfile(scenarios) and all(os.path.isfile(os.path.splitext(p)[0] + ".review.json") for p in plans)
                  and (a.visual or all(p.get("ct") != 2 for p in loaded)))
    code = test_stage("check-plan runs the tests" if runs_tests else None)
    if code:
        return code
    code = stage("check-plan", ["check-plan", addon, *plans, "--out", os.path.join("build", "review.json")] + visual)
    if code:
        return code
    if runs_tests:
        with open(os.path.join("build", "review.json"), encoding="utf-8") as fh:
            covered = json.load(fh)["routes"]
        if set(addon_tocs(addon)) - set(covered):  # the plans leave out a client that the addon supports
            code = test_stage()
            if code:
                return code
    why, need = None, True
    try:
        tocs = addon_tocs(addon)
        need = set(tocs) == set(CLIENT_ALIAS) or None  # an addon for one client has nothing to verify on the other
        if set(tocs) != set(CLIENT_ALIAS):
            why = "it needs a TOC for both clients"
        elif set(scenario_requirements(scenarios)) != set(CLIENT_ALIAS):
            why = "it needs scenarios for both clients in tests/scenarios.json"
    except (OSError, ValueError) as e:
        why = str(e)
    commands = []
    if not why:
        version = toc_version_raw(tocs["era"]["toc"])
        faults = os.path.join(addon, "tests", "faults.json")
        for p, b in zip(plans, builds):
            commands.append(["verify-addon", addon, p, "--expect-version", version, "--offline-only",
                             "--out", os.path.splitext(b)[0] + ".verify.json"] + (["--faults", faults] if os.path.isfile(faults) else []))
    code = stage("verify-addon", *commands, skip=why, need=need)
    if code:
        return code
    cards = sum(len(s["steps"]) for p in loaded for s in expand_cases(p)["sections"])  # one card for each case
    print("CHECK PASSED. %d card%s still need%s a live run." % (cards, "" if cards == 1 else "s", "s" if cards == 1 else ""))
    print("Next: import %s in game with /ct, run it, then: ct collect" % ", ".join(builds))
    return 0

def main(argv=None):
    for st in (sys.stdout, sys.stderr):   # a Windows console may use a legacy code page
        if hasattr(st, "reconfigure"):
            st.reconfigure(encoding="utf-8", errors="replace")
    load_env()
    ap = argparse.ArgumentParser(prog="ct")
    sub = ap.add_subparsers(dest="cmd", required=True)
    specs_help = "folder of the addon's openspec specs that covers names are checked against (default: the nearest openspec/specs above the plan)"
    toc_help = "the addon's folder (the one with its TOC): warn when the version step accepts an older build than its ## Version:. Without it the plan's offline.toc is read when that file exists"
    p = sub.add_parser("validate", help="check a plan file against the plan format and print its section and step counts"); p.add_argument("plan"); p.add_argument("--specs", help=specs_help); p.add_argument("--addon-src", dest="addon_src", help=toc_help); p.add_argument("--strict", action="store_true", help="exit 1 when any plan warning is printed")
    p = sub.add_parser("compile", help="turn a plan file into the !CT1! string the game imports (to stdout, or to -o)"); p.add_argument("plan"); p.add_argument("-o"); p.add_argument("--specs", help=specs_help); p.add_argument("--addon-src", dest="addon_src", help=toc_help)
    p = sub.add_parser("coverage", help="list the addon's slash subcommands, settings and spec requirements that the plans cover or leave unused (reads the addon's Lua source)"); p.add_argument("plans", nargs="+")
    p.add_argument("--addon-src", dest="addon_src", required=True, help="the addon's folder (the one with its TOC): Slash*.lua gives the subcommands, its option tables the setting keys")
    p.add_argument("--specs", help="requirements: folder of the addon's openspec specs (default: openspec/specs next to the addon folder, when it exists)")
    p.add_argument("--tests", help="folder of the addon's unit tests: `-- covers: <Requirement name>` comments in its *.lua files count toward requirements (default: tests next to the addon folder, when it exists)")
    p.add_argument("--harness", action="store_true", help="read the setting keys from the options tables the addon registers with AceConfigRegistry-3.0 when its TOC loads in the fake client (needs luajit; runs the addon's Lua: use addons you trust); falls back to the source when the registry is empty")
    p.add_argument("--evidence", action="store_true", help="join the newest finished run of each plan: passed, failed or never-run"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence"))
    p.add_argument("--format", choices=("md", "json"), default="md")
    p = sub.add_parser("replay", help="judge a plan's log and fact checks against a saved-variables fixture folder or a collected run (needs luajit)"); p.add_argument("plan"); p.add_argument("--sv", help="folder with the SavedVariables *.lua files and an optional fixture.json"); p.add_argument("--run", help="a collected run id: use the saved-variable copies collected with its newest revision"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence"), help="evidence folder for --run"); p.add_argument("-o")
    p.add_argument("--fact", nargs=2, metavar=("STEP", "KEY"), help="replay one required last-value fact")
    p.add_argument("--expect-version", help="required target version for --run with --fact")
    p.add_argument("--save-fixture", help="save a reproduced numeric --run --fact failure in a new folder")
    p = sub.add_parser("offline", help="run a plan's offline block (mocks, entry calls, fake events) in the fake client (needs luajit). It runs the addon's Lua: use addons you trust"); p.add_argument("plan"); p.add_argument("--addons", default=default_addons(), help="folder that holds the addon checkouts; the plan's toc is read from inside it (default: the folder above this repository, or above the current folder when ct.py runs from an installed skill)"); p.add_argument("-o"); p.add_argument("--specs", help=specs_help); p.add_argument("--build", help="split the nil-read report with the census of this build (tests/manifests/*.json); needed when the interface matches several builds"); p.add_argument("--client", choices=(*CLIENT_ALIAS, "both"), help="run the block with the TOC of offline.tocs for that client; both runs it twice and prefixes each case with its client. Without it the block runs once with offline.toc, as before")
    p.add_argument("--ui-helper", action="append", default=[], help="require this Blizzard UI helper on each load (repeatable, implies --ui-source)")
    p.add_argument("--ui-source", action="store_true", help="require pinned Blizzard UI providers on every plan load at level 9 and up (needed at levels 10 and 11)")
    p = sub.add_parser("replay-flow", help="play a plan's steps in the fake client and report plan mistakes (needs luajit). Log lines the plan expects are written by the replay: it checks the plan, not the addon"); p.add_argument("plan"); p.add_argument("--hooks", help="Lua hooks file for steps that need more than a Pass (see docs/authoring-plans.md)"); p.add_argument("--specs", help=specs_help)
    p = sub.add_parser("lines", help="check that each log line and fact key a plan asserts appears in the addon's Lua source"); p.add_argument("plan"); p.add_argument("--addon-src", dest="addon_src", required=True, help="the addon's folder (the one with its TOC)"); p.add_argument("--strict", action="store_true", help="exit 1 when a line is missing"); p.add_argument("--all-runs", dest="all_runs", action="store_true", help="count a pattern as not found unless one source line holds every literal part of it in order")
    p = sub.add_parser("decode", help="print the JSON inside a !CT1! plan or run string, or a file that holds one"); p.add_argument("string_or_file")
    p = sub.add_parser("from-md", help="convert a Markdown test plan into a draft plan file to review"); p.add_argument("md"); p.add_argument("--addon", required=True, help="the addon's folder name; the log sources of %s are filled in, any other addon's are left for you to write" % ", ".join(sorted(LOGS))); p.add_argument("-o", required=True)
    p = sub.add_parser("sv2json", help="print a saved-variables .lua file as JSON"); p.add_argument("file")
    p = sub.add_parser("collect", help="copy the saved variables (and screenshots) the game wrote into the evidence folder"); p.add_argument("--src", default=os.environ.get("CT_WTF"), help="one WTF folder; wins over --wow"); p.add_argument("--wow", default=os.environ.get("CT_WOW"), help="game folder; collects _classic_era_ and _forever_ (WTF and Screenshots)"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence"))
    p.add_argument("--shots", default=os.environ.get("CT_SHOTS"), help="folder with game screenshots (default: Screenshots next to --src, if it exists)")
    p.add_argument("--plan", help="plan file: collect the saved variables it reads (logs.*.global, its addon) and CheckThat's own, not the default four addons")
    p.add_argument("--shot-slack", dest="shot_slack", type=float, default=2, help="seconds a screenshot may lie outside an attempt's window and still match it (default 2)")
    p.add_argument("--verbose", action="store_true", help="name each screenshot that matched no attempt, with the nearest step and the gap in seconds")
    p.add_argument("--all-shots", dest="all_shots", action="store_true", help="copy screenshots that matched no attempt to runs/<id>/unassigned-shots/ of the nearest run")
    p = sub.add_parser("setup", help="create the per-user Python environment with the tools' requirements (PyYAML, jsonschema) that the ct launcher and the skills use; needs Python 3 with venv and network access once")
    p.add_argument("--ui-source", nargs="?", const="both", choices=("era", "forever", "both"), help="instead, download Blizzard's own UI code for one or both clients to a folder of this user, or verify the copy that is there (needs Git and LuaJIT, and network access once for each game version)")
    p = sub.add_parser("doctor", help="say where collect looks for saved variables, what it finds, the file times and the likely reason for a miss (reads folder listings only)"); p.add_argument("--src", default=os.environ.get("CT_WTF"), help="one WTF folder; wins over --wow"); p.add_argument("--wow", default=os.environ.get("CT_WOW"), help="game folder"); p.add_argument("--plan", help="look for the files collect --plan would copy"); p.add_argument("--tools", action="store_true", help="check only Python, its packages and LuaJIT (exit 0 when ready); saved variables are not read")
    p.add_argument("--compare-skills", metavar="DIR", help="with --tools, compare this toolkit's guides and examples with a directory containing the three skills")
    p = sub.add_parser("recordings", help="turn the CTProbe saved variables (CTProbe.lua after /ctp record and /reload) into <folder>/<client>.json, the recorded calls a plan mock can name (docs/offline-and-recordings.md, Record what your addon needs)"); p.add_argument("--src", help="the CTProbe.lua saved-variables file from the game folder"); p.add_argument("-o", dest="out", help="folder for the recording, such as a folder in your addon's repository that the plan's offline.recordings names (default in a checkout: tools/recordings; an installed copy of the tools needs -o, because an update replaces it)"); p.add_argument("--merge", action="store_true", help="keep the calls of the existing file that this run did not record (this run wins where both have a call)"); p.add_argument("--contribute", action="store_true", help="print, between markers, the calls this run recorded that tools/recordings/<client>.json lacks or holds in another shape and that fit signatures.json, ready for a pull request (docs/harvesting.md); writes no file, so an installed copy needs no -o"); p.add_argument("--suggest", metavar="FOLDER", help="run the addon's ct tests in FOLDER and print the /ctp record lines for the game calls that answered nothing (#372); writes no file"); p.add_argument("--client", choices=("era", "forever", "both"), default="both", help="with --suggest: one client only"); p.add_argument("--tests", metavar="DIR", help="with --suggest: the addon's ct tests folder, as for ct test --tests")
    p = sub.add_parser("shapes", help=MAINTAINER_NOTE + "merge the counts and types that /ctp shapes saved (CTProbe.lua after /reload) into tools/clients/measured-shapes.json, one entry for each undocumented read-only function"); p.add_argument("--src", required=True, help="the CTProbe.lua saved-variables file from the game folder"); p.add_argument("-o", dest="out", help="the file to write (default: tools/clients/measured-shapes.json)")
    p = sub.add_parser("check-plan", help="check a plan before you give it to a player: routes, a replay of the import and test evidence")
    p.add_argument("addon", help="trusted addon source folder")
    p.add_argument("plans", nargs="+", help="YAML plans in handoff order, each beside NAME.review.json")
    p.add_argument("--build-dir", default="build", help="create missing .ct files here and reject stale imports")
    p.add_argument("--expect-version", help="require a specific addon TOC version")
    p.add_argument("--hooks", help="trusted replay hooks for a single plan")
    p.add_argument("--scenarios", help="default: ADDON/tests/scenarios.json")
    p.add_argument("--faults", help="default: ADDON/tests/faults.json")
    p.add_argument("--ui-source", action="store_true", help="require both verified UI source pins")
    p.add_argument("--jobs", type=int)
    p.add_argument("--category", action="append", help="also review this category with its prerequisites")
    p.add_argument("--visual", action="store_true", help="verify declared ct: 2 rendered outcomes with Playwright")
    p.add_argument("--visual-profile", choices=("synthetic", "local"), default="local",
                   help="use local assets or explicitly allow the synthetic fixture font")
    p.add_argument("--art", metavar="DIR", help="extracted assets for --visual")
    p.add_argument("--wow", metavar="DIR", help="local installation for --visual")
    p.add_argument("--retry", action="append", help="also review a same-run retry by step ID")
    p.add_argument("--done", action="append", help="reuse an already verified prerequisite for the retry route only")
    p.add_argument("--out", help="write the JSON review here and print a short summary")
    p = sub.add_parser("verify-addon", help="verify required scenarios, seeded faults and live checks on both clients")
    p.add_argument("addon")
    p.add_argument("plan")
    p.add_argument("--expect-version", required=True)
    p.add_argument("--scenarios", help="default: ADDON/tests/scenarios.json")
    p.add_argument("--faults", metavar="FILE", help="require named checks to catch the selected addon mutations")
    p.add_argument("--hooks", help="trusted Lua replay hooks for full and focused replay")
    p.add_argument("--dest", default=os.path.join(ROOT, "evidence"))
    p.add_argument("--probe", action="append", default=[], help="saved CTProbe.lua after /ctp behavior, once per client")
    p.add_argument("--jobs", type=int, help="parallel test processes (default: available CPUs up to 8)")
    p.add_argument("--ui-source", action="store_true", help="require both pinned local Blizzard UI trees for level 9 and up scenarios and seeded controls (needed at levels 10 and 11)")
    p.add_argument("--offline-only", action="store_true", help="check only the offline criteria in CI")
    p.add_argument("--require-attempt-writer", metavar="VERSION", help="fail unless one finished run per client has every matched attempt opened and finished by this CheckThat version")
    p.add_argument("--require-error-coverage", action="store_true", help="fail when a matched attempt did not record confirmed Lua error coverage (formatRev 10)")
    guides = p.add_mutually_exclusive_group()
    guides.add_argument("--handoff", metavar="DIR", help="write plan.ct and a replayed guide.txt for remaining client checks")
    guides.add_argument("--diagnostic-handoff", metavar="DIR", help="replay cards linked to scenario defaults without granting verification")
    p.add_argument("--out", help="write the report to this file instead of stdout")
    p = sub.add_parser("behavior", help=MAINTAINER_NOTE + "compare /ctp behavior with the same client build offline")
    p.add_argument("--src", required=True, help="CTProbe.lua saved after /ctp behavior or /ctp tablecheck")
    comparisons = p.add_mutually_exclusive_group()
    comparisons.add_argument("--table-keys", action="store_true", help="compare a historical table key reading")
    comparisons.add_argument("--freeze-writes", action="store_true", help="compare the manual /ctp tablecheck reading")
    p = sub.add_parser("gaps", help=MAINTAINER_NOTE + "check and merge the gap readings that CTProbe v19 saved (CTProbe.lua after /reload) into tools/clients/measured-gaps.json, and print what each client still needs (#424)"); p.add_argument("--src", required=True, help="the CTProbe.lua saved-variables file from the game folder"); p.add_argument("-o", dest="out", help="the file to write (default: tools/clients/measured-gaps.json)"); p.add_argument("--check", action="store_true", help="print what is collected and what is left; write nothing")
    p.add_argument("--selection-pair", action="store_true", help="use the explicit Forever 71427 two-direction selection capture")
    p.add_argument("--preview", action="store_true", help="check calibration after merging with existing readings in memory; write nothing")
    p = sub.add_parser("values", help=MAINTAINER_NOTE + "merge the return values that /ctp values saved (CTProbe.lua after /reload) into tools/clients/measured-values.json: numbers, booleans, tables of those and only the strings the game writes, re-checked here"); p.add_argument("--src", required=True, help="the CTProbe.lua saved-variables file from the game folder"); p.add_argument("-o", dest="out", help="the file to write (default: tools/clients/measured-values.json)")
    p = sub.add_parser("census", help=MAINTAINER_NOTE + "write tests/manifests/<client>-<build>.json from the census that /ct census saved (docs/harvesting.md), or compare two manifests with --diff OLD NEW"); p.add_argument("--src", default=os.environ.get("CT_WTF"), help="one WTF folder; wins over --wow"); p.add_argument("--wow", default=os.environ.get("CT_WOW"), help="game folder; reads _classic_era_ and _forever_"); p.add_argument("-o", help="folder for the manifests (default: tests/manifests)"); p.add_argument("--diff", nargs=2, metavar=("OLD", "NEW"), help="print added, removed and type-changed names between two manifests")
    p = sub.add_parser("test", help="run the addon's own tests (tests/test_*.lua and tests/*_test.lua that call ct.test) in the fake client, once for each client the folder has a TOC for (needs luajit; docs/addon-tests.md). It runs the addon's Lua and the tests: use addons you trust"); p.add_argument("folder", nargs="?", default=".", help="the addon's folder, the one with its TOC files (default: the current folder)"); p.add_argument("--client", choices=(*CLIENT_ALIAS, "both"), default="both", help="run one client only (default: each client the folder has a TOC for)"); p.add_argument("--name", help="run only the tests whose name contains this text"); p.add_argument("--recordings", help="your own recordings folder (ct recordings -o), for mocks that name a recording"); p.add_argument("--tests", metavar="DIR", help="run the test_*.lua and *_test.lua in this folder instead of <folder>/tests, for tests kept outside the folder the addon ships"); p.add_argument("-j", "--jobs", type=int, default=None, help="parallel test processes (default at least one per client, up to 8 by CPU count, 1 runs serially)"); p.add_argument("--fail-fast", action="store_true", help="stop after the first failing test file"); p.add_argument("--timing", action="store_true", help="also print to stderr how long each test file took, and how often it loaded and reloaded the client"); p.add_argument("--no-optional-deps", dest="optional_deps", action="store_false", default=True, help="skip OptionalDeps sibling addons (load RequiredDeps only)"); p.add_argument("--strict", action="store_true", help="fail on errors reaching the error handler, unmodeled stub calls, and census globals read as nil"); p.add_argument("--confidence", action="store_true", help="print a behavioral confidence summary (unmodeled stubs, typed defaults, guessed keys, nil reads, handled errors per client)"); p.add_argument("--confidence-min", dest="confidence_min", choices=("LOW", "PARTIAL", "HIGH"), help="exit 1 when any client's behavioral confidence is below this level"); p.add_argument("--format", choices=("text", "json", "junit"), default="text", help="output format (default: text)"); p.add_argument("-o", "--out", metavar="FILE", help="write output to this file instead of stdout"); p.add_argument("--watch", action="store_true", help="re-run tests when addon or test files change (#475)"); p.add_argument("--watch-interval", dest="watch_interval", type=float, default=1.0, help="seconds between file polls in --watch mode (default: 1.0)"); p.add_argument("--once", action="store_true", help="with --watch: exit after one run")
    p.add_argument("--ui-helper", action="append", default=[], help="require this Blizzard UI helper on each load (repeatable, implies --ui-source)")
    p.add_argument("--ui-source", action="store_true", help="require pinned Blizzard UI providers on every selected test load")
    p.add_argument("--require-current-measurements", action="store_true",
                   help="fail when an attributed measured answer uses a nearest template, contains a redaction or lacks a matching client build")
    p.add_argument("--require-scenarios", metavar="FILE", help="require a JSON map of client to scenario to named assertion labels and optional event sequences")
    p.add_argument("--render", metavar="DIR", help="write a private offline UI timeline")
    p.add_argument("--capture-interval", type=int, metavar="MS", help="sample after virtual frames")
    p.add_argument("--art", metavar="DIR", help="local extracted assets for rendering")
    p.add_argument("--wow", metavar="DIR", help="local game storage for rendering")
    p.add_argument("--live", action="store_true", help="drive a paused test on loopback")
    p.add_argument("--pause-at", metavar="LABEL", help="stop at an explicit ctx.capture label")
    p.add_argument("--replay-input", metavar="FILE", help="replay a live input recording")
    p = sub.add_parser("drift", help="compare what the offline block predicts (offline.predicts) with the steps of real runs, for each client (needs luajit). It runs the addon's Lua: use addons you trust"); p.add_argument("plan"); p.add_argument("--addons", default=default_addons(), help="folder that holds the addon checkouts (as for offline)"); p.add_argument("--tests", help="addon folder whose ct test suite (predicts option) is also compared"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence")); p.add_argument("--specs", help=specs_help); p.add_argument("--format", choices=("text", "json"), default="text"); p.add_argument("--expect-version", dest="expect_version", help="compare only runs of this addon version (the version of the checkout under test)"); p.add_argument("--strict", action="store_true", help="exit 1 when a prediction was wrong or no step was compared")
    p.add_argument("--require-evidence", action="store_true", help="require current, checked evidence for every prediction (needs --expect-version)")
    p = sub.add_parser("capture-drift", help="emit /ctp record commands for steps where offline predictions drifted from real runs"); p.add_argument("plan"); p.add_argument("--addons", default=default_addons()); p.add_argument("--tests", help="addon folder whose ct test suite (predicts option) is also compared"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence")); p.add_argument("--specs", help=specs_help); p.add_argument("--expect-version", dest="expect_version"); p.add_argument("--format", choices=("text", "json"), default="text")
    p = sub.add_parser("drift-total", help="maintainer tool, output may change: add up ct drift --format json reports and count offline passes that failed in the game, for each client"); p.add_argument("reports", nargs="+", metavar="REPORT"); p.add_argument("--format", choices=("text", "json"), default="text")
    p = sub.add_parser("mutate", help="run mutation testing against an addon's ct test suite"); p.add_argument("addon", help="addon checkout folder"); p.add_argument("--files", nargs="+", help="glob(s) to limit mutated files"); p.add_argument("--limit", type=int, default=0); p.add_argument("--seed", type=int, default=1); p.add_argument("--jobs", type=int, default=1); p.add_argument("--timeout", type=int, default=60); p.add_argument("--client", choices=("era", "forever")); p.add_argument("--format", choices=("md", "json"), default="md"); p.add_argument("--list", action="store_true", dest="list_only")
    sub.add_parser("slots", help="show how many test processes may run on this computer, its free memory and load, and which runs hold a slot (CT_SLOTS=N sets the limit, CT_SLOTS=off turns it off)")
    p = sub.add_parser("census-diff", help="maintainer tool, output may change: compare two client census JSON snapshots and report API, widget, enum, CVar, frame, and template changes"); p.add_argument("old", help="older census JSON"); p.add_argument("new", help="newer census JSON"); p.add_argument("--format", choices=("text", "json"), default="text")
    p = sub.add_parser("report", help="summarize the collected runs: pass, fail and unverified steps (md, json or junit)"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence")); p.add_argument("--expect-version", dest="expect_version", help="warn about a run that tested another version of the addon (default: the ## Version: of the TOC from --addon-src or the --plan file's offline.toc)"); p.add_argument("--addon-src", dest="addon_src", help="the addon's folder (the one with its TOC): its ## Version: is the expected version when --expect-version is not given"); p.add_argument("--plan", dest="plan_file", help="warn about a run made from another version of this plan file")
    p.add_argument("--format", choices=("md", "json", "junit"), default="md", help="md also writes REPORT.md; json and junit go to stdout (or --out)")
    p.add_argument("--strict", action="store_true", help="exit 1 when any step failed or is unverified, there are no runs, or a revision could not be read")
    p.add_argument("--lines", action="store_true", help="put the log lines that decided each check (and values the checks saw) in json and junit; they can hold private data")
    p.add_argument("--stacks", action="store_true", help="put saved error call stacks in json and junit (md always shows them); they can hold private paths")
    p.add_argument("--out", help="write the json or junit report to this file")
    p.add_argument("--failed-only", action="store_true", help="md only: runs and steps that failed or are unverified")
    p = sub.add_parser("show", help="print one run, or one step of it with every attempt, log excerpt and error stack"); p.add_argument("run", help="run id, or part of it that names one run"); p.add_argument("step", nargs="?"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence"))
    p = sub.add_parser("browse", help="open the read-only evidence viewer (needs a terminal and Textual: requirements-tui.txt)"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence"))
    p = sub.add_parser("status", help="check what the evidence folder holds: readable revisions, conflicts, sizes"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence")); p.add_argument("--json", action="store_true")
    p.add_argument("--watch", action="store_true", help="print status again every --interval seconds until Ctrl-C"); p.add_argument("--interval", type=float, default=5)
    p = sub.add_parser("import-results", help="add the run record from a /ct export string (or a file that holds one) to the evidence folder"); p.add_argument("string_or_file"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence"))
    p = sub.add_parser("diff", help="compare two finished runs step by step: regressed, fixed, newly-unverified, still-failing, not-comparable, added, removed"); p.add_argument("a", help="run id (or part of it) to compare from"); p.add_argument("b", help="run id (or part of it) to compare to"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence"))
    p.add_argument("--format", choices=("md", "json"), default="md"); p.add_argument("--strict", action="store_true", help="exit 1 when a step regressed"); p.add_argument("--include-open", dest="include_open", action="store_true", help="allow a run that has not ended")
    p = sub.add_parser("trend", help="one row for each step, one column for each finished run of a plan, with flaky steps marked"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence")); p.add_argument("--addon"); p.add_argument("--title", help="plan title")
    p.add_argument("--by", choices=("client", "character", "build", "version", "target"), help="name each column by this value of its run (version is the CheckThat version that wrote it, target is the version of the addon under test)"); p.add_argument("--last", type=int, help="only the newest N runs of each plan")
    p.add_argument("--format", choices=("md", "json"), default="md"); p.add_argument("--include-open", dest="include_open", action="store_true", help="add runs that have not ended")
    ap_visual = sub.add_parser("visual", help=MAINTAINER_NOTE + "compare or approve optional browser captures")
    ap_visual.add_argument("action", choices=("test", "approve"))
    ap_visual.add_argument("directory")
    ap_visual.add_argument("--name")
    ap_visual.add_argument("--baselines")
    p = sub.add_parser("init", help="write a starter test, tests/test_smoke.lua, for an addon with no ct test, and run it. It never overwrites a file"); p.add_argument("addon", nargs="?", default=".", help="the addon's folder, the one with its TOC files (default: the current folder)")
    p = sub.add_parser("check", help="run the handoff steps in order and stop at the first failure: validate, compile, lines, test, check-plan, verify-addon. It runs the addon's Lua: use addons you trust"); p.add_argument("addon", help="the addon's folder, the one with its TOC files"); p.add_argument("plans", nargs="*", help="YAML plans in handoff order. Without a plan, only the tests run"); p.add_argument("--visual", action="store_true", help="pass --visual to check-plan (ct: 2 plans need it)"); p.add_argument("--visual-profile", choices=("local", "synthetic"), help="pass --visual and this profile to check-plan: synthetic works without the game's fonts"); p.add_argument("--strict", action="store_true", help="for CI: also fail on a log line or fact key that the source lacks, a missing required scenario, and a skipped stage that applies to the addon"); p.add_argument("--tests", metavar="DIR", help="folder of the ct tests when it is not ADDON/tests. check-plan and verify-addon read only ADDON/tests"); p.add_argument("--report", metavar="FILE", help="also write one Markdown page with the offline, browser and game results for each client"); p.add_argument("--dest", default=os.path.join(ROOT, "evidence"), help="the evidence folder for --report (see ct collect)")
    ap.format_help = lambda: grouped_help(sub)
    argv = sys.argv[1:] if argv is None else list(argv)
    if argv and not argv[0].startswith("-") and argv[0] not in sub.choices:
        import difflib
        close = difflib.get_close_matches(argv[0], list(sub.choices), n=1)
        ap.exit(2, "unknown command '%s'.%s Run ct --help for the list\n" % (argv[0], " Did you mean '%s'?" % close[0] if close else ""))
    a = ap.parse_args(argv)
    PARSED.setdefault("a", a)  # ct check and ct init run other commands inside: the first one is the author's
    if a.cmd == "init":
        return cmd_init(a)
    if a.cmd == "check":
        return cmd_check(a)
    if a.cmd == "visual":
        from visual.session import compare
        return compare(a)
    if getattr(a, "ui_helper", None):
        for name in a.ui_helper:
            if not all(re.fullmatch(r"[A-Za-z_]\w*", part, re.ASCII) for part in name.split(".")):
                ap.error("--ui-helper expects a Lua name or dotted path")
        a.ui_source = True
    w = installed_dest_warning(a)
    if w:
        print(w, file=sys.stderr)

    if a.cmd == "setup":
        if a.ui_source:
            import ui_source
            try:
                return ui_source.main(["--prepare", a.ui_source])
            except (ValueError, OSError, subprocess.CalledProcessError) as e:
                print("error:", e, file=sys.stderr); return 2
        return cmd_setup()
    if a.cmd == "validate":
        plan = load_yaml(a.plan)
        errs = validate(plan, plan_requirements(plan, a.plan, a.specs))
        for e in errs:
            print("error:", e)
        wn = 0
        if not errs:
            wn = print_warnings(plan, plan_toc(plan, a.addon_src))
            for w in stamp_warnings():
                print("warning: " + w)
        if errs:
            print("%d errors" % len(errs))
            return 1
        if a.strict and wn:
            print("%d warnings (strict)" % wn)
            return 1
        print("ok")
        return 0
    if a.cmd == "coverage":
        plans, specs = [], a.specs or os.path.join(os.path.dirname(os.path.abspath(a.addon_src)), "openspec", "specs")
        specs = specs if os.path.isdir(specs) else None
        tdir = a.tests or os.path.join(os.path.dirname(os.path.abspath(a.addon_src)), "tests")
        if a.tests and not os.path.isdir(tdir):
            print("error: --tests %s is not a folder" % a.tests, file=sys.stderr); return 2
        if a.tests and not specs:
            print("error: --tests needs the addon's openspec specs folder (pass --specs)", file=sys.stderr); return 2
        tests = test_covers(tdir) if specs and os.path.isdir(tdir) else None
        for path in a.plans:
            plan = load_yaml(path)
            errs = validate(plan, set(requirement_names(specs)) if specs else None)
            for e in errs:
                print("error: %s: %s" % (path, e), file=sys.stderr)
            if errs:
                return 2
            plans.append(plan)
        try:
            d = coverage_data(plans, a.addon_src, specs, latest_runs(a.dest) if a.evidence else None, tests, a.harness)
        except ValueError as e:
            print("error:", e, file=sys.stderr); return 2
        print(json.dumps(dict(d, format=JSON_FORMAT), indent=1, sort_keys=True) if a.format == "json" else coverage_text(d))
        return 0
    if a.cmd == "compile":
        plan = load_yaml(a.plan)
        errs = validate(plan, plan_requirements(plan, a.plan, a.specs))
        if errs:
            for e in errs:
                print("error:", e, file=sys.stderr)
            return 1
        w = version_lag_warning(plan, plan_toc(plan, a.addon_src))
        if w:
            print("warning: " + w, file=sys.stderr)  # stdout may be the compiled string
        s = encode(merge_sections(plan))
        if len(s) > MAX_ENCODED:
            print("error: the compiled plan is %d characters; the game imports at most %d. Split it into a plan set, or shorten its text" % (len(s), MAX_ENCODED), file=sys.stderr)
            return 1
        if a.o:
            write_out(a.o, s + "\n")
        else:
            print(s)
        return 0
    if a.cmd == "replay":
        plan = load_yaml(a.plan)
        if bool(a.sv) == bool(a.run):
            print("error: give either --sv <fixture folder> or --run <run id>", file=sys.stderr); return 2
        try:
            if a.fact and a.o and (a.save_fixture or a.sv):
                folder = a.save_fixture or a.sv
                if any(os.path.realpath(a.o) == os.path.realpath(os.path.join(folder, name))
                       for name in ("CheckThat.lua", "fixture.json")):
                    raise ValueError("write JUnit output separately from the fact fixture")
            if a.run and a.fact:
                if not a.expect_version:
                    raise ValueError("--run with --fact requires --expect-version")
                items, notes = replay_failed_fact(plan, a)
            else:
                if a.save_fixture or a.expect_version:
                    raise ValueError("--save-fixture and --expect-version require --run with --fact")
                fixture, pick = (a.sv, []) if a.sv else run_sv_files(a.dest, a.run)
                if a.run:
                    for f in fixture:
                        print("replay: using %s" % os.path.relpath(f, a.dest), file=sys.stderr)
                items, notes = replay_plan(plan, fixture, fact=a.fact)
                notes = pick + notes
        except (OSError, ValueError, RuntimeError) as e:
            print("error:", e, file=sys.stderr); return 2
        for n in notes:
            print("replay:", n, file=sys.stderr)
        n = lambda k: sum(i["result"] == k for i in items)
        print("replay: %d passed, %d failed, %d not judged offline" % (n("pass"), n("fail"), n("skipped")), file=sys.stderr)
        xml = replay_junit(plan, items)
        if a.o:
            write_out(a.o, xml)
        else:
            print(xml, end="")
        return 1 if n("fail") else 0
    if a.cmd == "replay-flow":
        plan = load_yaml(a.plan)
        try:
            code, text = replay_flow(plan, a.hooks, plan_requirements(plan, a.plan, a.specs))
        except (ValueError, RuntimeError) as e:
            print("error:", e, file=sys.stderr); return 2
        print(text, end="")
        return code
    if a.cmd == "lines":
        plan = load_yaml(a.plan)
        partial = []
        found, missing = lines_check(plan, a.addon_src, all_runs=a.all_runs, partial=partial)
        print("lines: %d found in the source, %d not found" % (len(found), len(missing)))
        pats = {(sid, text): p for sid, _, text, p in asserted_lines(plan, runs=True) if p}
        for sid, label, text in missing:
            print("  not found  %s  %s: %r" % (sid, label, text))
            if ALTERNATION.search((pats.get((sid, text)) or ("",))[0]):
                print("    Lua patterns have no alternation: (a|b) matches the text a|b. Write one check for each choice.")
        if not a.all_runs:
            for sid, label, text in partial:
                print("  partly found  %s  %s: %r (no one source line holds every literal part in order; --all-runs counts it as not found)" % (sid, label, text))
        return 1 if missing and a.strict else 0
    if a.cmd == "offline":
        plan = load_yaml(a.plan)
        clients = list(CLIENT_ALIAS) if a.client == "both" else [a.client]
        items, props, report, warnings, empty_report = [], {}, "", [], ""
        if len(clients) > 1 and a.build:
            print("error: --build names one build, and --client both runs two clients with different builds: run each client with --client era or forever", file=sys.stderr); return 2
        try:
            reqs = plan_requirements(plan, a.plan, a.specs)
            def run_block(cl):
                info = {}
                got = offline_plan(plan, a.addons, reqs, info, cl, pin_ui_source=a.ui_source, ui_helpers=a.ui_helper)
                return got, info

            for cl, (got, info) in by_client(clients, run_block).items():
                rep, build = nil_read_report(info.get("interface"), info.get("nilReads") or [], census_manifests(), a.build)
                if len(clients) > 1:  # both clients: every case names its client, so the two runs read apart
                    for i in got:
                        i["step"] = "%s.%s" % (cl, i["step"]); i["label"] = "%s: %s" % (cl, i["label"])
                    rep = "%s:\n%s" % (cl, rep) if rep else rep
                    if info.get("interface"): props["interface." + cl] = info["interface"]
                    if build: props["build." + cl] = build
                else:
                    if info.get("interface"): props["interface"] = info["interface"]
                    if build: props["build"] = build
                for key in ("uiSourcePin", "uiSourceProviders"):
                    if key in info:
                        props[key + ("." + cl if cl else "")] = info[key]
                items += got; report += rep
                warnings += [w for w in info.get("warnings") or [] if w not in warnings]
                er = empty_call_report(info.get("emptyCalls") or [])
                empty_report += ("%s: %s" % (cl, er)) if er and len(clients) > 1 else er
                for line in assumption_lines(info.get("chosenDefaults") or []) + window_lines(info.get("windowAnswers")):
                    empty_report += (cl + ": " if cl and len(clients) > 1 else "") + line + "\n"
                if info.get("needsLevel10"):
                    empty_report += level10_report(toc_client(info["interface"]), info["needsLevel10"]) + "\n"
        except (ValueError, RuntimeError) as e:
            print("error:", e, file=sys.stderr); return 2
        bad = sum(i["result"] == "fail" for i in items)
        print("offline: %d passed, %d failed" % (len(items) - bad, bad), file=sys.stderr)
        if "level" not in plan["offline"]:
            print(OFFLINE_LEVEL_WARNING, file=sys.stderr)
        print(report, end="", file=sys.stderr)
        for w in warnings:
            print("warning: " + w, file=sys.stderr)
        print(empty_report, end="", file=sys.stderr)
        xml = replay_junit(plan, items, props, report)
        if a.o:
            write_out(a.o, xml)
        else:
            print(xml, end="")
        return 1 if bad else 0
    if a.cmd == "test":
        def _watch_mtimes():
            roots = [a.folder] + ([a.tests] if a.tests else [])
            snap = {}
            if a.require_scenarios and os.path.isfile(a.require_scenarios):
                snap[a.require_scenarios] = os.path.getmtime(a.require_scenarios)
            for root in roots:
                if not root or not os.path.isdir(root):
                    continue
                for dirpath, _, files in os.walk(root):
                    for fn in files:
                        if fn.endswith((".lua", ".toc", ".xml")):
                            fp = os.path.join(dirpath, fn)
                            try:
                                snap[fp] = os.path.getmtime(fp)
                            except OSError:
                                pass
            return snap

        def _run_once():
            try:
                required = scenario_requirements(a.require_scenarios) if a.require_scenarios else {}
                audit = bool(a.confidence or a.confidence_min or required or a.require_current_measurements or a.ui_source)
                visual = None
                if a.render or a.live or a.replay_input or a.pause_at or a.art or a.wow or a.capture_interval is not None:
                    from visual.session import Session
                    visual = Session(a)
                try:
                    got = addon_tests(a.folder, None if a.client == "both" else a.client, a.name, a.recordings, a.tests,
                                      jobs=1 if visual and visual.live else a.jobs, fail_fast=a.fail_fast, fail_on_error=a.strict,
                                      optional_deps=a.optional_deps, check_scenarios=required, track_measurements=audit,
                                      pin_ui_source=a.ui_source, ui_helpers=a.ui_helper, visual=visual, timing=a.timing)
                    if visual and (visual.results or all(row["ok"] for row in got["results"])):
                        visual.finish(got["results"])
                finally:
                    if visual:
                        visual.assets.close()
            except (ValueError, OSError) as e:
                print("error:", e, file=sys.stderr); return 2
            if a.timing:
                print("\n".join(timing_lines(got["timing"])), file=sys.stderr)
            res = got["results"]
            if not required and not any(r["name"] for r in res) and all(r["ok"] for r in res):
                ran = " or ".join(got["clients"])
                if got["leftOut"]:
                    print("error: no test runs on %s: every test%s has clients without it" % (ran, " that matches %r" % a.name if a.name else ""), file=sys.stderr); return 2
                if a.name:
                    print("error: no test matches %r" % a.name, file=sys.stderr); return 2
            manifests = census_manifests()
            strict_failures = strict_test_failures(got, manifests) if a.strict else []
            bad = sum(not r["ok"] for r in res)
            conf = confidence_report(got) if audit else None
            measured = got.get("measuredCalls", {}) if audit else {}
            readings = []
            scenarios = scenario_report(got, required)
            gates = []
            if a.require_current_measurements:
                from verify_addon import approximate_calls, current_calls
            for client, calls in sorted(measured.items()):
                for api, counts in sorted(calls.items()):
                    details = " ".join(f"{key}={n}" for key, n in sorted(counts.items()) if n)
                    label = f"{client} measurement {api} {details}"
                    readings.append(label)
                    if a.require_current_measurements and (approximate_calls({api: counts}) or not current_calls({api: counts})):
                        gates.append(label + " requires current exact or derived answers")
            if a.ui_source:
                for client, row in conf.items():
                    if not _pos(row.get("uiSourceProviders")) or row.get("uiSourceErrors"):
                        gates.append(f"{client} requires Blizzard UI providers without source errors on every test load")
            if a.confidence_min:
                for client, c in conf.items():
                    if CONFIDENCE_RANK.get(c["level"], 0) < CONFIDENCE_RANK[a.confidence_min]:
                        gates.append("%s confidence %s below %s" % (client, c["level"], a.confidence_min))
            for row in scenarios:
                if row["status"] != "verified":
                    gates.append("%s scenario %s: %s (missing checks: %s)" % (
                        row["client"], row["scenario"], row["status"], ", ".join(row["missingChecks"]) or "none"))
                    if row.get("failedCheck"):
                        gates[-1] += " failed check: " + row["failedCheck"]
                    if row.get("missingEvents"):
                        gates[-1] += " missing event sequence: " + " -> ".join(
                            f'{ev["event"]} ({ev["source"]})' if isinstance(ev, dict) else ev for ev in row["missingEvents"])
            failed = bool(bad or strict_failures or gates)
            if a.format == "json":
                payload = test_json(got, strict=a.strict, strict_failures=strict_failures)
                if conf is not None:
                    payload["confidence"] = conf
                if scenarios:
                    payload["scenarios"] = scenarios
                    if any("matchedEvents" in row for row in scenarios):
                        qualified = any(isinstance(e, dict) for row in scenarios
                                        for key in ("matchedEvents", "missingEvents") for e in row.get(key, []))
                        payload["format"] = 3 if qualified else 2
                if conf and any(c.get("chosenDefaults") for c in conf.values()):
                    payload["format"] = 4
                if conf and any(c.get("mockAnswers") for c in conf.values()):
                    payload["format"] = 5
                if conf and any("uiSourceProviders" in c for c in conf.values()):
                    payload["format"] = 6
                if readings or a.require_current_measurements:
                    payload.update(format=7, measuredCalls=measured)
                if any("failedCheck" in row for row in scenarios):
                    payload["format"] = 7
                if a.ui_source:
                    payload["format"] = 8
                if any("fidelity" in row for row in scenarios):
                    payload["format"] = 9
                if any(row.get("expectedAbsent") or row.get("fidelity", {}).get("unverifiedAbsences") for row in got["results"]):
                    payload["format"] = 10
                if conf:
                    payload["format"] = 11
                if gates:
                    payload.update(ok=False, gateFailures=gates)
                out_text = json.dumps(payload, indent=1, sort_keys=True) + "\n"
                if a.out:
                    write_out(a.out, out_text)
                else:
                    print(out_text, end="")
                return 1 if failed else 0
            if a.format == "junit":
                out_text = test_junit(got, strict_failures=strict_failures + gates, scenarios=scenarios, confidence=conf)
                if a.out:
                    write_out(a.out, out_text)
                else:
                    print(out_text, end="")
                return 1 if failed else 0
            lines = []
            for i, r in enumerate(res):
                what = "%s  %s" % (r["file"], r["name"]) if r["name"] else r["file"]
                lines.append("%-5s %-8s %s%s" % ("ok" if r["ok"] else "FAIL", r["client"], what, "" if r["ok"] else ": " + r["detail"]))
                key = (r["client"], r["file"])
                if key in got["outputs"] and (i + 1 == len(res) or (res[i + 1]["client"], res[i + 1]["file"]) != key):   # what the file wrote, after its lines
                    for line in got["outputs"][key].rstrip("\n").split("\n"):
                        lines.append("      | " + line)
            for cl in CLIENT_ALIAS:
                if cl in got["nilReads"]:
                    interface, names = got["nilReads"][cl]
                    build = got.get("builds", {}).get(cl)
                    use_build = build if (build and any(m.get("interface") == interface and str(m.get("build")) == str(build) for m in manifests)) else None
                    rep, _ = nil_read_report(interface, names, manifests, build=use_build)
                    lines.append(("%s: %s" % (cl, rep)).rstrip("\n"))
                for w in got["warnings"].get(cl, []):
                    lines.append("%s: warning: %s" % (cl, w))
                er = empty_call_report(got["emptyCalls"].get(cl, []))
                if er:
                    lines.append(("%s: %s" % (cl, er)).rstrip("\n"))
                if cl in got["needsLevel10"]:
                    lines.append(level10_report(cl, got["needsLevel10"][cl]))
            if got["skipped"]:
                lines.append("skipped %d file(s) that do not call ct.test: %s" % (len(got["skipped"]), ", ".join(got["skipped"][:5]) + (", ..." if len(got["skipped"]) > 5 else "")))
            for msg in strict_failures:
                lines.append("strict: " + msg)
            if scenarios:
                for scenario in scenarios:
                    lines.extend(scenario_fidelity_lines(scenario))
                lines.append("Scenarios: %d of %d verified" % (sum(r["status"] == "verified" for r in scenarios), len(scenarios)))
            lines.extend("gate: " + msg for msg in gates)
            summary = "test: %d passed, %d failed" % (len(res) - bad, bad)
            if strict_failures:
                summary += ", %d strict" % len(strict_failures)
            lines.append(summary)
            if conf is not None:
                lines.append(confidence_text(conf))
                lines.extend(readings)
                if a.require_current_measurements and not readings:
                    lines.append("No measured answers attributed to addon code.")
            out_text = "\n".join(lines) + "\n"
            if a.out:
                write_out(a.out, out_text)
            else:
                print(out_text, end="")
            return 1 if failed else 0

        if not a.watch:
            return _run_once()
        last = _watch_mtimes()
        rc = _run_once()
        if a.once:
            return rc
        try:
            while True:
                time.sleep(max(0.1, a.watch_interval))
                cur = _watch_mtimes()
                if cur != last:
                    last = cur
                    print("\n--- file change detected, re-running ct test ---", file=sys.stderr)
                    _run_once()
        except KeyboardInterrupt:
            return 0
    if a.cmd == "decode":
        s = a.string_or_file
        if os.path.exists(s):
            s = open(s, encoding="utf-8").read()
        print(json.dumps(decode(s), indent=1, sort_keys=True))
        return 0
    if a.cmd == "from-md":
        import yaml
        plan = nativize(from_md(a.md, a.addon))
        os.makedirs(os.path.dirname(os.path.abspath(a.o)), exist_ok=True)
        with open(a.o, "w", encoding="utf-8") as f:
            f.write("# Draft converted from %s. Review assertions, then promote diagnostic ones.\n" % os.path.basename(a.md))
            yaml.safe_dump(plan, f, sort_keys=False, allow_unicode=True, width=100)
        errs = validate(plan)
        for e in errs:
            print("error:", e)
        if not errs:
            print_warnings(plan)
        print("%d sections, %d steps" % (len(plan["sections"]), sum(len(s["steps"]) for s in plan["sections"])))
        return 1 if errs else 0
    if a.cmd == "sv2json":
        print(json.dumps(sv_json(a.file), indent=1, sort_keys=True))
        return 0
    if a.cmd == "recordings":
        return cmd_recordings(a)
    if a.cmd == "shapes":
        return cmd_shapes(a)
    if a.cmd == "values":
        return cmd_values(a)
    if a.cmd == "check-plan":
        import plan_check
        return plan_check.command(a)
    if a.cmd == "verify-addon":
        import verify_addon
        return verify_addon.command(a)
    if a.cmd == "behavior":
        return cmd_behavior(a)
    if a.cmd == "gaps":
        return cmd_gaps(a)
    if a.cmd == "doctor":
        return cmd_doctor(a)
    if a.cmd == "collect":
        if not a.shots and (a.src or not a.wow):
            guess = os.path.join(os.path.dirname(os.path.abspath(a.src or default_src())), "Screenshots")
            a.shots = guess if os.path.isdir(guess) else None
        return cmd_collect(a)
    if a.cmd == "census":
        return cmd_census(a)
    if a.cmd == "import-results":
        s = a.string_or_file
        if os.path.exists(s):
            s = open(s, encoding="utf-8").read()
        run = decode(s)
        try:
            check_major(run)   # before kind or anything else: a newer major may have renamed them
        except MajorError as e:
            print("not imported:", e, file=sys.stderr); return 1
        if not isinstance(run, dict) or run.get("kind") != "results":
            print("not a results string", file=sys.stderr); return 1
        try:
            res = write_revision(a.dest, run)
        except (ValueError, OSError, TypeError, KeyError) as e:
            print("not imported:", e, file=sys.stderr); return 1
        if res == "conflict":
            msg = "run %s revision %s already stored with different content" % (safe_name(run["runId"]), run.get("revision"))
            note_problem(a.dest, msg)
            print("not imported: run %s revision %s is already stored with different content" % (run["runId"], run.get("revision")), file=sys.stderr)
            return 1
        print("imported" if res == "new" else "already imported", run["runId"], "rev", run.get("revision")); return 0
    if a.cmd == "drift":
        if a.require_evidence and not a.expect_version:
            print("error: --require-evidence needs --expect-version", file=sys.stderr)
            return 2
        plan = load_yaml(a.plan)
        try:
            plan_preds = predictions(plan, a.addons, plan_requirements(plan, a.plan, a.specs)) if (plan.get("offline") or {}).get("predicts") else {}
            test_preds = test_predictions(addon_tests(a.tests)) if a.tests else {}
            all_preds = merge_predictions(plan_preds, test_preds)
            if not all_preds:
                all_preds = predictions(plan, a.addons, plan_requirements(plan, a.plan, a.specs))
            skipped = []
            runs = latest_runs(a.dest, skipped if a.require_evidence else None, verify_identity=a.require_evidence)
            rep = drift_report(all_preds, runs, plan.get("addon"), plan.get("title"), a.expect_version)
            if a.require_evidence:
                builds = {}
                for fl in all_preds:
                    key = FLAVOR.get(fl, fl)
                    if key not in CLIENT_ALIAS:
                        raise ValueError("unknown prediction client: " + str(fl))
                    with open(os.path.join(ROOT, "tools", "clients", key + ".json"), encoding="utf-8") as f:
                        builds[key] = json.load(f).get("build")
                    if not builds[key]:
                        raise ValueError("missing census build for " + key)
                rep["evidence"] = drift_evidence(all_preds, runs, merge_sections(plan), a.expect_version, builds)
                conflicts = revision_conflicts(a.dest)
                if conflicts:
                    rep["evidence"].update(complete=False, conflictingRevisions=conflicts)
                if skipped:
                    rep["evidence"].update(complete=False, unreadableRevisions=len(skipped))
        except (ValueError, RuntimeError, OSError, KeyError) as e:
            print("error:", e, file=sys.stderr); return 2
        fmt = 2 if rep.get("evidence", {}).get("conflictingRevisions") else JSON_FORMAT
        print(json.dumps(dict(rep, format=fmt), indent=1) if a.format == "json" else drift_text(rep))
        if a.require_evidence and not rep["evidence"]["complete"]:
            return 1
        return 1 if a.strict and (rep["drift"] or not any(s["total"] for s in rep["flavors"].values())) else 0
    if a.cmd == "drift-total":
        try:
            reports = []
            for name in a.reports:
                with open(name, encoding="utf-8") as f:
                    reports.append(json.load(f))
            rep = drift_total(reports)
        except (ValueError, OSError, KeyError, TypeError) as e:
            print("error:", e, file=sys.stderr); return 2
        print(json.dumps(dict(rep, format=JSON_FORMAT), indent=1) if a.format == "json" else drift_total_text(rep))
        return 0
    if a.cmd == "capture-drift":
        plan = load_yaml(a.plan)
        empty_calls, nil_reads = {}, {}
        try:
            plan_preds = predictions(plan, a.addons, plan_requirements(plan, a.plan, a.specs)) if (plan.get("offline") or {}).get("predicts") else {}
            test_preds = {}
            if a.tests:
                got = addon_tests(a.tests)
                test_preds = test_predictions(got)
                empty_calls = got.get("emptyCalls") or {}
                nil_reads = got.get("nilReads") or {}
            all_preds = merge_predictions(plan_preds, test_preds)
            if not all_preds:
                all_preds = predictions(plan, a.addons, plan_requirements(plan, a.plan, a.specs))
            rep = drift_report(all_preds, latest_runs(a.dest), plan.get("addon"), plan.get("title"), a.expect_version)
        except (ValueError, RuntimeError) as e:
            print("error:", e, file=sys.stderr); return 2
        captured = capture_drift_commands(rep, empty_calls, nil_reads)
        print(json.dumps({"format": JSON_FORMAT, "capture": captured}, indent=1) if a.format == "json" else capture_drift_text(captured))
        return 0
    if a.cmd == "slots":
        print(slots.status())
        return 0
    if a.cmd == "mutate":
        sys.path.insert(0, os.path.join(ROOT, "tools"))
        import mutate as mutate_mod
        return mutate_mod.mutate_addon(a.addon, globs=a.files, limit=a.limit, seed=a.seed, jobs=a.jobs, timeout=a.timeout, fmt=a.format, list_only=a.list_only, client=a.client)
    if a.cmd == "census-diff":
        with open(a.old, encoding="utf-8") as f:
            old_data = json.load(f)
        with open(a.new, encoding="utf-8") as f:
            new_data = json.load(f)
        rep = client_census_diff(old_data, new_data)
        print(json.dumps(dict(rep, format=JSON_FORMAT), indent=1) if a.format == "json" else client_census_diff_text(rep))
        return 0
    if a.cmd == "report":
        skipped = []
        runs = latest_runs(a.dest, skipped, verify_identity=a.strict)
        for rid, f, why in skipped:
            print("warning: run %s: %s is unreadable (%s); %s" % (rid, f, why, "the report shows an older revision" if rid in runs else "the run is not in this report"), file=sys.stderr)
        digest = scope = None
        if a.plan_file:
            try:
                scope = load_yaml(a.plan_file)
                digest = encode(merge_sections(scope)).split("!")[2]
            except (OSError, IndexError, KeyError, ValueError) as e:
                print("error: cannot read the digest of %s: %s" % (a.plan_file, e), file=sys.stderr); return 2
        expect = a.expect_version
        if not expect:   # #226: the version under test is the one in the addon's TOC
            toc = plan_toc(scope or {}, a.addon_src)
            expect = toc and toc_version_raw(toc)
            if expect:
                print("report: expected version %s, from %s" % (expect, os.path.basename(toc)), file=sys.stderr)
        for w in run_warnings(runs, expect, digest, scope and scope.get("addon"), scope and scope.get("title")):
            print("warning: " + w, file=sys.stderr)
        if a.format == "md":
            txt = report_text(runs, a.dest, failed_only=a.failed_only)
            os.makedirs(a.dest, exist_ok=True)
            open(os.path.join(a.dest, "REPORT.md"), "w", encoding="utf-8").write(txt)
        else:
            txt = (report_json if a.format == "json" else report_junit)(runs, a.dest, a.stacks, a.lines)
        if a.out and a.format != "md":
            write_out(a.out, txt)
        else:
            print(txt)
        if a.strict and skipped:
            print("strict: %d run(s) have a revision that could not be read" % len({s[0] for s in skipped}), file=sys.stderr)
            return 1
        if a.strict and (not runs or bad_steps(models(runs))):
            print("strict: %s" % ("no runs" if not runs else "%d step(s) failed or are unverified" % bad_steps(models(runs))), file=sys.stderr)
            return 1
        return 0
    if a.cmd == "diff":
        skipped = []
        runs = latest_runs(a.dest, skipped)
        ids = []
        for name in (a.a, a.b):
            try:
                ids.append(find_run(runs, name))
            except ValueError as e:
                out = [s for s in skipped if s[0] == name]
                print("error: run %s was left out: %s" % (name, out[0][2]) if out else "error: %s" % e, file=sys.stderr); return 2
        for rid in ids:
            if not finished(runs[rid]) and not a.include_open:
                print("error: run %s is not finished: end it, or add --include-open" % rid, file=sys.stderr); return 2
        d = diff_data(ids[0], runs[ids[0]], ids[1], runs[ids[1]], plan_store(a.dest))
        d["warnings"] += ["run %s: %s: %s" % s for s in skipped if s[0] in ids]
        for w in d["warnings"]:
            print("warning:", w, file=sys.stderr)
        print(json.dumps(dict(d, format=JSON_FORMAT), indent=1, sort_keys=True) if a.format == "json" else diff_text(d))
        if a.strict and d["counts"].get("regressed"):
            print("strict: %d step(s) regressed" % d["counts"]["regressed"], file=sys.stderr); return 1
        return 0
    if a.cmd == "trend":
        skipped = []
        runs = latest_runs(a.dest, skipped)
        t = trend_data(runs, plan_store(a.dest), a.addon, a.title, a.by, a.last, a.include_open)
        t["warnings"] += ["left out: %s" % s for s in left_out(skipped)]
        for w in t["warnings"]:
            print("warning:", w, file=sys.stderr)
        if not t["groups"]:
            print("error: no %srun matches" % ("" if a.include_open else "finished "), file=sys.stderr); return 2
        print(json.dumps(dict(t, format=JSON_FORMAT), indent=1, sort_keys=True) if a.format == "json" else trend_text(t))
        return 0
    if a.cmd == "browse":
        import ct_tui   # only here: the viewer and Textual stay optional
        return ct_tui.main(["--dest", a.dest])
    if a.cmd == "show":
        try:
            print(show_text(latest_runs(a.dest), a.dest, a.run, a.step))
        except ValueError as e:
            print("error:", e, file=sys.stderr); return 2
        return 0
    if a.cmd == "status":
        if a.watch:
            if a.json:
                print("error: --watch and --json do not go together", file=sys.stderr); return 2
            return status_watch(a.dest, a.interval, tty=sys.stdout.isatty())
        rows, problems, extra = status_data(a.dest)
        if a.json:
            print(json.dumps({"format": JSON_FORMAT, "runs": rows, "problems": problems, **extra, "ok": not problems}, indent=1, sort_keys=True))
        else:
            print(status_text(rows, problems, extra, a.dest))
        return 1 if problems else 0


PARSED = {}  # the options of the last ct command, for next_step


def next_step(argv, code):
    """The one command to run after this one, or None. Printed on stderr, so stdout keeps its format."""
    a = PARSED.get("a")
    if a is None or getattr(a, "json", False) or getattr(a, "watch", False) or getattr(a, "format", "text") in ("json", "junit"):
        return None
    cmd = a.cmd
    report = "ct report" + (" --dest " + shlex.quote(a.dest) if getattr(a, "dest", None) not in (None, os.path.join(ROOT, "evidence")) else "")
    first = getattr(a, "folder", None) or getattr(a, "plan", None) or "."
    again = shlex.join(["ct"] + list(argv))
    done = {
        "setup": "add the CT_UI_SOURCE lines above to ~/.checkthat.env, then run: ct doctor --tools" if getattr(a, "ui_source", None) else "ct doctor --tools",
        "validate": "ct check ADDON_FOLDER " + shlex.quote(first),
        "lines": "ct check ADDON_FOLDER " + shlex.quote(first),
        "test": shlex.join(["ct", "check", first]),
        "check-plan": "import the plan in game with /ct, run it, type /reload, then run: ct collect",
        "collect": report,
        "import-results": report,
    }
    failed = {
        "validate": "fix the first error above, then run: " + again,
        "lines": "fix the first line above in the plan or the addon, then run: " + again,
        "test": "fix the first FAIL above, then run: %s (--name TEXT runs one test)" % again,
        "check-plan": "fix the first problem above, then run: " + again,
        "collect": "ct doctor",
    }
    if cmd == "collect" and code == 0 and not latest_runs(a.dest):
        return "ct doctor (no run found yet)"
    return done.get(cmd) if code == 0 else failed.get(cmd) if code == 1 else None


if __name__ == "__main__":
    sys.modules["ct"] = sys.modules["__main__"]  # plan_check and the other tools import ct: one module, so one KEPT
    code = main()
    hint = next_step(sys.argv[1:], code)
    if hint:
        sys.stdout.flush()
        print("Next: " + hint, file=sys.stderr)
    sys.exit(code)
