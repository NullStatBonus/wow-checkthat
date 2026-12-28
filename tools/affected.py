#!/usr/bin/env python3
"""Pick the tests that a change can affect, with the reason for each one (#1087). Standard library only.

  .venv/bin/python tools/affected.py record [-j N]          run the suite once and save which test calls which Lua function
  .venv/bin/python tools/affected.py [--base REF] [--run]   print the picked tests; --run also runs them (make test-affected)

Every level 9 test loads every model, so a list of loaded files says nothing. The record keeps calls instead: a copy of this
checkout gets a marker in each Lua function, and each test file or Python test class says which markers it passed. It also says which files it read as
text. A changed function picks the tests that called it. Code inside a function can only run after that function did, so when the outer
function changed, its callers are enough.

When the effect is not certain, the whole area runs: no record, a file no rule knows, or a test that did not pass while it was recorded.
"""
import argparse
import collections
import concurrent.futures
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lua_functions
import run_py_tests
import slots

ROOT = run_py_tests.ROOT
RECORD = os.path.join(ROOT, "build", "affected.json")
FORMAT = 2
PART_BYTES = 90000  # tests/run.lua
RECORDER = """
local dir = os.getenv("CT_CALLS_DIR")
local seen, read, exit, open, lines = {}, {}, os.exit, io.open, io.lines
local methods = { _ct = function(_, n) seen[n] = true end }
getmetatable("").__index = setmetatable(methods, { __index = string })
local function note(path)
    if type(path) == "string" then read[path] = true end
end
io.open = function(path, mode, ...)
    if not (mode and tostring(mode):match("[wa]")) then note(path) end
    return open(path, mode, ...)
end
io.lines = function(path, ...)
    if path == nil then return lines() end
    note(path)
    return lines(path, ...)
end
local function save()
    local name = os.tmpname()
    os.remove(name)
    local h = open(dir .. "/" .. name:match("[^/]+$"), "w")
    if not h then return end
    for n in pairs(seen) do h:write(n, "\\n") end
    for path in pairs(read) do h:write("=", path, "\\n") end
    h:close()
    seen, read = {}, {}
end
local last = newproxy(true)
getmetatable(last).__gc = save
debug.getregistry().ct_calls = last
os.exit = function(...) save(); exit(...) end
"""
# Python reads: sitecustomize.py, which each Python process loads first. The runner's own discovery loads every test, so it does not count.
READER = """
import os, sys
_seen = set()
_out = os.open(os.path.join(os.environ["CT_CALLS_DIR"], "py%d" % os.getpid()), os.O_WRONLY | os.O_CREAT | os.O_APPEND)
def _hook(event, args):
    if event not in ("open", "os.listdir", "os.scandir") or not isinstance(args[0], (str, bytes)) or event == "open" and (args[2] or 0) & 3:
        return
    argv = getattr(sys, "argv", None) or [""]
    if argv[0].endswith("run_py_tests.py") and "--worker" not in argv:
        return
    path = os.path.abspath(os.fsdecode(args[0]))
    if path not in _seen:
        _seen.add(path)
        os.write(_out, ("=" + path + "\\n").encode("utf-8", "surrogateescape"))
sys.addaudithook(_hook)
"""
# These Lua tests write what Python tests read (ci-python in the Makefile).
FIXTURES = {"export-runs.json": "lua:tests/test_export_schema.lua", "hits-run.json": "lua:tests/test_hits.lua",
            "ctprobe-gaps-run.json": "lua:tests/test_ctprobe_gaps.lua"}
PLANS = {"keepthat": "tests/fixtures/keepthat.yaml", "lootcheck": "examples/LootCheck/plans/rendered.yaml"}  # plans kept elsewhere (Makefile)
DOCS = ["py:test_ct.ToolkitLinks", "py:test_ct.AgentContract", "py:test_ct.NamedTools", "py:test_ct.ReadmeSkills",
        "lua:tests/test_readme.lua", "lua:tests/test_docs_settings.lua"]


def git(*args, cwd=ROOT):
    return subprocess.run(["git", *args], cwd=cwd, check=True, stdout=subprocess.PIPE).stdout


def read(path):
    with open(path, encoding="utf-8", errors="surrogateescape", newline="") as fh:
        return fh.read()


def changed_names(base):
    """Files that differ between a commit and the working copy, with new and deleted ones."""
    names = git("diff", "--no-renames", "--name-only", "-z", base).decode().split("\0")
    names += git("ls-files", "-z", "-o", "--exclude-standard").decode().split("\0")
    return sorted(set(filter(None, names)))


def lua_tests():
    found = [p for p in glob.glob(os.path.join(ROOT, "tests", "test_*.lua")) + glob.glob(os.path.join(ROOT, "tests", "character", "test_*.lua"))
             if not p.endswith("/test_level9_character.lua")]  # its parts run instead (tests/run.lua)
    out = []
    for p in sorted(found):
        name = "lua:" + os.path.relpath(p, ROOT).replace(os.sep, "/")
        parts = min(8, -(-os.path.getsize(p) // PART_BYTES))
        out += [name] if parts <= 2 else ["%s@%d/%d" % (name, i, parts) for i in range(1, parts + 1)]
    return out


def path_of(test):
    """The file of a test, from the root of this repository."""
    return test[4:].split("@")[0] if test.startswith("lua:") else "tools/" + test[3:].split(".")[0] + ".py"


def lua_command(test):
    """(command, environment) of a Lua test. "file@2/4" runs every fourth test of a very large file, as tests/run.lua does."""
    name, _, part = test[4:].partition("@")
    return ["luajit", name], {"CT_TEST_PART": part} if part else {}


def digest(text):
    return hashlib.sha1(text.encode("utf-8", "surrogateescape")).hexdigest()[:12]


def py_tests():
    found, broken = run_py_tests.discover()
    if broken:
        sys.exit("\n".join("%s failed to load:\n%s" % one for one in broken))
    return sorted({"py:" + ".".join(unit.split(".")[:2]) for unit in found})


def is_source(path):
    """Lua code that tests run. The tests themselves are picked by their own name."""
    return path.endswith(".lua") and path.startswith(("CheckThat/", "tests/", "tools/")) \
        and not re.search(r"(^|/)(test_[^/]*\.lua|fixtures/|replay/)", path)


# ---------------------------------------------------------------- record

def split_env():
    """(the environment without Blizzard's code, the variables that load it)"""
    source = {k: os.path.abspath(v) for k, v in os.environ.items() if k in ("CT_UI_SOURCE_ERA", "CT_UI_SOURCE_FOREVER") and v}
    if source:
        source["CT_UI_SOURCE_ALLOW_TESTS"] = "1"  # tests/harness.lua ignores the folders in a test without it
    return {k: v for k, v in os.environ.items() if not k.startswith("CT_UI_SOURCE_")}, source


def record(jobs):
    start = time.time()
    work = tempfile.mkdtemp(prefix="ct-affected-")
    try:
        tree = os.path.join(work, "wow-checkthat")
        subprocess.run(["git", "clone", "-q", ROOT, tree], check=True)
        for name in changed_names("HEAD"):
            if not os.path.isfile(os.path.join(ROOT, name)):
                os.remove(os.path.join(tree, name))
            else:
                os.makedirs(os.path.dirname(os.path.join(tree, name)), exist_ok=True)
                shutil.copy2(os.path.join(ROOT, name), os.path.join(tree, name))
        os.symlink(os.path.join(ROOT, ".venv"), os.path.join(tree, ".venv"))
        subprocess.run(["make", "-s", "build"], cwd=tree, check=True, stdout=subprocess.DEVNULL)
        tests = lua_tests() + py_tests()
        digests = {p: digest(read(os.path.join(tree, p))) for p in set(map(path_of, tests))}  # before any marker, and before the next edit
        owner, count = [None], 0  # marker number -> (file, number of the function in it)
        files = {}
        for path in git("ls-files", "*.lua", cwd=tree).decode().split("\n") + git("ls-files", "-o", "--exclude-standard", "*.lua", cwd=tree).decode().split("\n"):
            if not is_source(path):
                continue
            full = os.path.join(tree, path)
            text = read(full)
            digests[path] = digest(text)
            found = lua_functions.functions(text)
            with open(full, "w", encoding="utf-8", errors="surrogateescape", newline="") as fh:
                fh.write(lua_functions.instrument(text, len(owner)))
            owner += [(path, n) for n in range(len(found))]
            files[path] = [not n or not f.empty for n, f in enumerate(found)]
        recorder, hooks = os.path.join(work, "recorder.lua"), os.path.join(work, "python")
        os.mkdir(hooks)
        for path, text in ((recorder, RECORDER), (os.path.join(hooks, "sitecustomize.py"), READER)):
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(text)
        real = os.path.realpath(tree)

        plain, source = split_env()

        def one(test):
            calls = tempfile.mkdtemp(dir=work)
            env = dict(plain, LUA_INIT="@" + recorder, PYTHONPATH=hooks, CT_CALLS_DIR=calls, CT_FORK="0", PYTHONDONTWRITEBYTECODE="1")
            kind, name = test.split(":", 1)
            if kind == "lua":
                command, part = lua_command(test)
                for more in [{}] + ([source] if source and re.search("/test_level(9|10)_", name) else []):  # with Blizzard's code other functions run
                    with slots.slot("record " + name) as held:
                        done = subprocess.run(command, cwd=tree, env=dict(env, **part, **more, **held), stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                    if done.returncode:
                        break
            else:  # run_py_tests takes a slot of its own
                done = subprocess.run([sys.executable, "tools/run_py_tests.py", "-j", "1", name], cwd=tree, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            hits, reads = set(), set()
            for part in glob.glob(os.path.join(calls, "*")):
                for line in read(part).splitlines():
                    if not line.startswith("="):
                        hits.add(int(line))
                        continue
                    path = os.path.relpath(os.path.realpath(os.path.join(tree, line[1:])), real).replace(os.sep, "/")
                    if path.startswith("build/plans/") and path.endswith(".ct"):
                        path = PLANS.get(path[12:-3], "plans/" + path[12:-3] + ".yaml")
                    if not path.startswith(("../", ".venv/", ".git/", "build/")):
                        reads.add(path)
            shutil.rmtree(calls)
            return test, done.returncode == 0, hits, reads, done.stdout[-600:].decode("utf-8", "replace")

        called, readers, always = collections.defaultdict(set), collections.defaultdict(set), []
        with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
            for test, ok, hits, reads, tail in pool.map(one, tests):
                count += 1
                if not ok:
                    always.append(test)
                    print("always runs, it does not pass while recorded: %s\n    %s" % (test, tail.strip().replace("\n", "\n    ")), flush=True)
                for n in hits:
                    called[owner[n]].add(test)
                for path in reads:
                    readers[path].add(test)
        index = {t: i for i, t in enumerate(tests)}
        sets, numbers = [], {}

        def number(group):
            group = tuple(sorted(index[t] for t in group))
            if group not in numbers:
                numbers[group] = len(sets)
                sets.append(group)
            return numbers[group]

        out = {path: [number(called.get((path, n), ())) if marked else None for n, marked in enumerate(found)] for path, found in sorted(files.items())}
        os.makedirs(os.path.dirname(RECORD), exist_ok=True)
        with open(RECORD + ".tmp", "w", encoding="utf-8") as fh:
            json.dump({"format": FORMAT, "commit": git("rev-parse", "HEAD").decode().strip(), "tests": tests, "always": always, "source": sorted(source),
                       "digests": digests, "sets": sets, "files": out,
                       "reads": {p: number(who) for p, who in sorted(readers.items())}}, fh, separators=(",", ":"))
        os.replace(RECORD + ".tmp", RECORD)
        print("recorded %d tests and %d functions in %d s: %s" % (count, len(owner) - 1, time.time() - start, os.path.relpath(RECORD, ROOT)))
    finally:
        shutil.rmtree(work, ignore_errors=True)


# ---------------------------------------------------------------- pick

class Picker:
    def __init__(self, rec, tests):
        self.rec, self.tests, self.why = rec, tests, {}
        self.notes = []

    def add(self, tests, why):
        for t in tests:
            if t in self.tests:
                self.why.setdefault(t, why)

    def everything(self, why):
        self.add(sorted(self.tests), why)

    def mentions(self, word, why, shared=True):
        """Every test that names the word: a Lua test in its file, a Python class in its own code or (shared) in the common code of its file."""
        pattern = re.compile(r"(?<![A-Za-z0-9_])" + re.escape(word) + r"(?![A-Za-z0-9_])")
        hits = [t for t in self.tests if any(pattern.search(part) for part in self.parts(t, shared))]
        self.add(hits, why)
        return hits

    def parts(self, test, shared):
        text = self.text(path_of(test))
        if test.startswith("lua:"):
            return [text]
        blocks = re.split(r"^(?=\S)", text, flags=re.M)
        name = re.compile(r"class %s\b" % re.escape(test.split(".")[1]))
        return [b for b in blocks if name.match(b) or shared and not re.match(r"class \w+\(.*TestCase", b)]

    _texts = {}

    def text(self, path):
        if path not in self._texts:
            try:
                self._texts[path] = read(os.path.join(ROOT, path))
            except OSError:
                self._texts[path] = ""
        return self._texts[path]

    def recorded(self, path):
        """The text of a file as the record saw it, or None. The record of uncommitted code has none."""
        shown = subprocess.run(["git", "show", "%s:%s" % (self.rec["commit"], path)], cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        text = shown.stdout.decode("utf-8", "surrogateescape")
        return text if shown.returncode == 0 and digest(text) == self.rec["digests"].get(path) else None

    def group(self, number):
        return [self.rec["tests"][i] for i in self.rec["sets"][number]]

    def lua(self, path, new):
        known = self.rec and self.rec["files"].get(path)
        if not known:
            return self.everything("no record for %s" % path)
        old = self.recorded(path)
        try:
            changed = lua_functions.changed(old, new or "") if old is not None else None
        except ValueError as err:
            return self.everything("%s does not parse: %s" % (path, err))
        if changed is None:
            return self.add(self.group(known[0]), "loads %s, which the record saw in another state" % path)
        for f in changed:
            n = f
            while known[n.number] is None:  # an empty function has no marker: its outer function's callers
                n = n.outer
            callers, where = self.group(known[n.number]), "%s:%d" % (path, f.line)
            if callers:
                self.add(callers, "calls %s, which changed" % where)
            else:
                self.notes.append("no test calls %s, which changed" % where)

    def file(self, path, old, new):
        base = os.path.basename(path)
        readers = self.rec and self.rec.get("reads", {}).get(path)
        if readers is not None:
            self.add(self.group(readers), "reads " + path)
        folder = path
        while self.rec and (old is None or new is None) and folder:  # a new or deleted file: who lists its folder?
            folder = os.path.dirname(folder)
            if (folder or ".") in self.rec["reads"]:
                self.add(self.group(self.rec["reads"][folder or "."]), "lists the files in " + (folder or "."))
                break
        if self.rec and (path == "tools/ct.py" or path.startswith("schema/")):
            for plan, number in self.rec["reads"].items():
                if plan.startswith("plans/") or plan in PLANS.values():
                    self.add(self.group(number), "reads a plan that %s builds" % path)
        if path == "plans/selftest.yaml":  # make build copies it into the addon
            self.everything("make build puts %s in CheckThat/Model/BuiltIn.lua" % path)
        if re.match(r"tests/(character/)?test_[^/]*\.lua$", path):
            self.add([t for t in self.tests if path_of(t) == path], "changed")
        elif re.match(r"tools/test_\w+\.py$", path):
            self.add([t for t in self.tests if t.startswith("py:" + base[:-3] + ".")], "changed")
        elif is_source(path):
            self.lua(path, new)
        elif path.startswith("tools/") and base.endswith(".py"):
            if not self.mentions(base[:-3], "uses " + path) and readers is None:
                self.everything("no test names " + path)
        elif base.endswith(".md") and not path.startswith(("skills/", "examples/", "tests/")):
            self.add(DOCS, "documentation changed")
            self.mentions(base, "reads " + path, shared=False)
        elif path.startswith("policy/"):
            self.add([t for t in self.tests if t.startswith("py:test_gates.")], "policy changed")
            self.notes.append("run make test-rego too: %s changed" % path)
        elif path.startswith(("plans/", "schema/", "tests/replay/")):
            self.add(["lua:tests/test_plan.lua", "lua:tests/test_replay.lua"] + [t for t in self.tests if t.startswith("py:test_ct.")], path + " changed")
            self.mentions(base, "reads " + path)
        elif path.startswith((".github/", "skills/")) or path in (".gitignore", ".pkgmeta", "Makefile"):
            self.add([t for t in self.tests if t.startswith("py:test_ct.")], path + " changed")
            self.mentions(base, "reads " + path)
        elif path.startswith("examples/") and path.count("/") > 1:
            self.add([t for t in self.tests if t.startswith("py:test_ct.")], path + " changed")
            self.mentions(path.split("/")[1], "uses " + "/".join(path.split("/")[:2]))
        elif re.match(r"tools/(ctprobe|visual-tests)/", path):
            if not self.mentions(path.split("/")[1], "uses " + path) and readers is None:
                self.everything("no test names " + path)
        elif readers is None or old is None:
            self.everything("no rule for " + path)


def load_record():
    try:
        with open(RECORD, encoding="utf-8") as fh:
            rec = json.load(fh)
        return rec if rec.get("format") == FORMAT else None
    except (OSError, ValueError):
        return None


def changes(base):
    """(path, old text or None, new text or None) for each file that differs between the base commit and the working copy."""
    for name in changed_names(base):
        old = subprocess.run(["git", "show", "%s:%s" % (base, name)], cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        full = os.path.join(ROOT, name)
        yield name, old.stdout.decode("utf-8", "surrogateescape") if old.returncode == 0 else None, read(full) if os.path.isfile(full) else None


def pick(changed, rec, tests):
    p = Picker(rec, set(tests))
    n = 0
    for path, old, new in changed:
        n += 1
        p.file(path, old, new)
    for name, producer in FIXTURES.items():
        readers = [t for t in tests if t.startswith("py:") and any(name in part for part in p.parts(t, True))]
        if producer in p.why:
            p.add(readers, "reads build/%s, which %s writes" % (name, path_of(producer)))
        elif any(t in p.why for t in readers):
            p.add([producer], "writes build/%s for a picked Python test" % name)
    if n and rec:
        p.add(rec["always"], "cannot be recorded, so it always runs")
        p.add([t for t in tests if t not in set(rec["tests"]) or rec["digests"].get(path_of(t)) != digest(p.text(path_of(t)))],
              "changed after the record was made")
    return p


def source_note(p):
    """A changed model can also break a test that passes without Blizzard's code."""
    if not any(re.search(r"tests/(fake_|harness|level9_helpers)", w) for w in list(p.why.values()) + p.notes):
        return None
    if len((p.rec or {}).get("source", ())) < 3:  # both folders and the switch
        return "the record does not cover Blizzard's code of both clients, which can call a changed model in other tests: run make test-uisource too"
    if len(split_env()[1]) < 3:
        return "set CT_UI_SOURCE_ERA and CT_UI_SOURCE_FOREVER to run the level 9 tests with Blizzard's code too"
    return None


def missed(base, lines):
    """(failed tests of a full run that the picker leaves out, how many failed tests the log lines name). See tools/main_report.py."""
    rec, tests = load_record(), lua_tests() + py_tests()
    if not rec:
        return None
    picked = pick(changes(base), rec, tests).why
    names = {os.path.basename(path_of(t)) + ("@" + t.split("@")[1].replace("/", "-") if "@" in t else ""): t for t in tests if t.startswith("lua:")}
    out, named = [], 0
    for line in lines:
        lua, py = re.match(r"FAIL (test_\w+\.lua(@\d+-\d+)?)$", line), re.match(r"(?:FAIL|ERROR): \w+ \((test_\w+\.\w+)", line)
        test = names.get(lua.group(1)) if lua else "py:" + py.group(1) if py else None
        named += test is not None
        if test and test not in picked and test not in out:
            out.append(test)
    return out, named


def run(p, jobs):
    failed = []
    def one(job):
        name, command, env = job
        with slots.slot(name) as held:
            done = subprocess.run(command, cwd=ROOT, env=dict(env, **held), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
        return name, done.returncode, done.stdout
    plain, source = split_env()
    lua = [(t[4:], *lua_command(t)) for t in sorted(p.why) if t.startswith("lua:")]
    work = [(name, command, dict(plain, **part)) for name, command, part in lua]
    if source:
        work += [(name + " with Blizzard's code", command, dict(plain, **part, **source)) for name, command, part in lua if re.search("/test_level(9|10)_", name)]
    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
        for name, code, text in pool.map(one, work):
            print(("ok    " if code == 0 else "FAIL  ") + name, flush=True)
            if code:
                failed.append(name)
                print(text)
    units = sorted(t[3:] for t in p.why if t.startswith("py:"))
    if units and subprocess.run([sys.executable, os.path.join("tools", "run_py_tests.py"), "-j", str(jobs), *units], cwd=ROOT).returncode:
        failed.append("Python tests")
    print("%d failed%s" % (len(failed), ": " + ", ".join(failed) if failed else ""))
    return 1 if failed else 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("command", nargs="?", choices=("pick", "record"), default="pick")
    ap.add_argument("--base", help="compare with this commit (default: the merge base with origin/main)")
    ap.add_argument("--run", action="store_true", help="run the picked tests")
    ap.add_argument("--list", action="store_true", help="print only the names of the picked tests, one on each line")
    ap.add_argument("-j", type=int, default=0, help="tests side by side")
    a = ap.parse_args(argv)
    jobs = a.j or min(run_py_tests.MAX_JOBS, slots.limit() if slots.setting() != 0 else slots.cpus())
    if a.command == "record":
        record(jobs)
        return 0
    base = a.base or git("merge-base", "HEAD", "origin/main").decode().strip()
    rec, tests = load_record(), lua_tests() + py_tests()
    p = pick(changes(base), rec, tests)
    if not rec:
        p.notes.append("no record in build/: make test-affected-record makes one, and the choice gets smaller")
    else:
        age = subprocess.run(["git", "rev-list", "--count", "--no-merges", rec["commit"] + "..HEAD"], cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.decode().strip()
        if age != "0":
            p.notes.append("the record is %s commits old. It does not know calls that are newer" % (age or "?"))
    if a.list:
        print("\n".join(sorted(p.why)))
        return 0
    groups = collections.defaultdict(list)
    for t, why in p.why.items():
        groups[why].append(t.split(":", 1)[1])
    for why, names in sorted(groups.items()):
        print("%s\n    %s" % (why, " ".join(sorted(names)) if len(names) <= 12 else "%d tests" % len(names)))
    note = source_note(p)
    for line in p.notes + ([note] if note else []):
        print("note: " + line)
    print("%d of %d tests picked" % (len(p.why), len(tests)))
    return run(p, jobs) if a.run and p.why else 0


if __name__ == "__main__":
    sys.exit(main())
