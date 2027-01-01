#!/usr/bin/env python3
"""Mutation check of the Lua suite: change the addon one small way at a time and see whether the tests notice.

    python3 tools/mutate.py [--files GLOB ...] [--limit N] [--seed N] [--jobs N] [--timeout S] [--format md|json] [--list]

Each mutant is one change to one file of CheckThat/ (Libs is skipped): a comparison flipped, and/or swapped, true/false
swapped, a RegisterEvent call dropped, a function's return value turned into nil, an `if` condition forced true or false.
The mutant runs in a private copy of CheckThat/, tests/, tools/, build/, docs/, examples/, plans/, schema/ and README.md against `luajit tests/run.lua`, with
CT_JOBS=1: the --jobs workers run mutants side by side, so each suite runs its files one at a time. A failing test kills the
mutant. A mutant that leaves every test passing survives: the suite does not check that code. A run past --timeout is reported
apart as timed out (a hang the mutant caused, or a machine too slow for the timeout), never as killed. Without --timeout the
limit is 4 times the slower of the two unchanged runs on this machine. The report gives the score (killed / killed + survived)
and lists the survivors and the timeouts by file and line. The exit code is 2 when no mutant ran or most of them timed out.

The run is on demand and takes about 2 seconds per mutant, so --limit picks a seeded random sample of N mutants (the same
seed gives the same sample). Run `make build` first: some tests read build/plans/*.ct. Mutants that are equal to the original
program (a comment, a string) are avoided by masking strings and comments before matching; a few equivalent mutants still
survive, so read the list before adding a test for each.
"""
import argparse
import concurrent.futures
import fnmatch
import hashlib
import json
import os
import queue
import random
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time

import slots

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COPY = ("CheckThat", "tests", "tools", "build", "docs", "examples", "plans", "schema", "README.md")

SLOWER = 4  # a mutant may take this many times as long as the unchanged suite: the --jobs workers share the machine
MIN_TIMEOUT = 30  # seconds: a very short suite still gets time to start
FIRST_TIMEOUT = 3600  # seconds for an unchanged run, which has no measured limit yet

LONG = re.compile(r"\[(=*)\[.*?\]\1\]", re.S)


def mask(text):
    """text with every string, long string and comment replaced by spaces of the same length (newlines kept)."""
    out = list(text)
    i, n = 0, len(text)
    def blank(a, b):
        for k in range(a, b):
            if out[k] != "\n":
                out[k] = " "
    while i < n:
        c = text[i]
        if text.startswith("--", i):
            m = re.match(r"--\[(=*)\[", text[i:])
            if m:
                end = text.find("]" + m.group(1) + "]", i)
                end = n if end < 0 else end + len(m.group(1)) + 2
            else:
                end = text.find("\n", i)
                end = n if end < 0 else end
            blank(i, end); i = end
        elif c in "\"'":
            j = i + 1
            while j < n and text[j] != c and text[j] != "\n":
                j += 2 if text[j] == "\\" else 1
            blank(i + 1, min(j, n)); i = j + 1
        elif c == "[" and re.match(r"\[=*\[", text[i:]):
            m = re.match(r"\[(=*)\[", text[i:])
            end = text.find("]" + m.group(1) + "]", i)
            end = n if end < 0 else end + len(m.group(1)) + 2
            blank(i, end); i = end
        else:
            i += 1
    return "".join(out)


# (name, regex on masked code, replacement function of the match)
def _swap(table):
    return lambda m: table[m.group(0)]

OPERATORS = [
    ("eq", re.compile(r"(?<![=~<>])(==|~=)(?!=)"), _swap({"==": "~=", "~=": "=="})),
    ("cmp", re.compile(r"(?<![=~<>-])(<=|>=|<|>)(?![=<>])"), _swap({"<=": ">", ">=": "<", "<": ">=", ">": "<="})),
    ("andor", re.compile(r"\b(and|or)\b"), _swap({"and": "or", "or": "and"})),
    ("bool", re.compile(r"\b(true|false)\b"), _swap({"true": "false", "false": "true"})),
    # (?=\r?$): a file with CRLF line endings (a Windows checkout) keeps its \r and still matches
    ("register", re.compile(r"^[ \t]*[\w.:]*RegisterEvent\([^()\n]*\)[ \t]*(?=\r?$)", re.M), lambda m: re.match(r"[ \t]*", m.group(0)).group(0) + "local _ = nil"),
    ("return-nil", re.compile(r"\breturn\s+(?!nil\b|end\b)([^\n]*?)(?=\s*(?:end\b|else\b|elseif\b|$))", re.M), lambda m: "return nil"),
    ("if-true", re.compile(r"\bif\s+(.+?)\s+then\b"), lambda m: "if true then"),
    ("if-false", re.compile(r"\bif\s+(.+?)\s+then\b"), lambda m: "if false then"),
    ("reset-count", re.compile(
        r"^([ \t]*)([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)[ \t]*=[ \t]*\2[ \t]*\+[ \t]*1(?=[ \t]*\r?$)",
        re.M | re.ASCII), lambda m: f"{m[1]}{m[2]} = 1"),
]


SKIP_DIRS = {"Libs", "tests", "test", ".git", ".venv", "build", "openspec", "__pycache__"}


def lua_files_in(base, globs=None):
    """Find .lua files under any addon folder, skipping libraries, tests and metadata dirs."""
    out = []
    for dirpath, dirs, files in os.walk(base):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS and not d.startswith(".")
                         and not os.path.islink(os.path.join(dirpath, d)))
        for fn in sorted(files):
            path = os.path.join(dirpath, fn)
            if fn.endswith(".lua") and not os.path.islink(path) and os.path.isfile(path):
                rel = os.path.relpath(path, base).replace(os.sep, "/")
                if not globs or any(fnmatch.fnmatch(rel, g) for g in globs):
                    out.append(rel)
    return out


def read_source(base, rel):
    with open(os.path.join(base, rel), encoding="utf-8", errors="surrogateescape", newline="") as f:
        return f.read()


def mutation_sites(src, operators):
    code = mask(src)
    for name, rx, rep in operators:
        for match in rx.finditer(code):
            new = rep(match)
            if new != match.group(0):
                yield name, match.start(), match.end(), new


def mutant(rel, src, name, start, end, new):
    return {"file": rel, "line": src.count("\n", 0, start) + 1, "op": name,
            "before": src[start:end].strip(), "after": new.strip(), "start": start, "end": end,
            "text": src[:start] + new + src[end:]}


def mutants_in(base, globs=None):
    """Generate mutants for every .lua file under base."""
    out = []
    for rel in lua_files_in(base, globs):
        src = read_source(base, rel)
        out.extend(mutant(rel, src, *site) for site in mutation_sites(src, OPERATORS))
    for i, mu in enumerate(out):
        mu["id"] = i
    return out


def selected_mutant(base, file, operator, source):
    """Apply one named operator to a unique, complete source line in one addon file."""
    if (not isinstance(file, str) or any(c in file for c in ("\\", ":", "\0"))
            or any(part in ("", ".", "..") for part in file.split("/"))
            or os.path.islink(os.path.abspath(base)) or file not in lua_files_in(base)):
        raise ValueError("mutation file must be a relative addon Lua file")
    operators = [op for op in OPERATORS if op[0] == operator]
    if not operators:
        raise ValueError("unknown mutation operator")
    if not isinstance(source, str) or not source.strip() or "\n" in source or "\r" in source:
        raise ValueError("mutation source must be one nonempty Lua line")

    src = read_source(base, file)
    line = source.strip()
    spans = []
    start = 0
    for text in src.split("\n"):
        if text.strip() == line:
            spans.append((start, start + len(text.removesuffix("\r"))))
        start += len(text) + 1
    if len(spans) != 1:
        raise ValueError("mutation source must match exactly one full Lua line")
    start, end = spans[0]
    sites = [site for site in mutation_sites(src, operators) if start <= site[1] < site[2] <= end]
    if len(sites) != 1:
        raise ValueError("mutation operator must match exactly once on the selected line")
    return dict(mutant(file, src, *sites[0]), id=0)


def mutate_addon(addon_dir, globs=None, limit=0, seed=1, jobs=1, timeout=60, fmt="md", list_only=False, client=None):
    """Run mutation testing against an addon folder using `ct.py test`."""
    addon_dir = os.path.abspath(addon_dir)
    all_m = mutants_in(addon_dir, globs)
    if limit and limit < len(all_m):
        all_m = random.Random(seed).sample(all_m, limit)
    if list_only:
        for mu in all_m:
            print("%s:%d  [%s]  %s  ->  %s" % (mu["file"], mu["line"], mu["op"], mu["before"][:60], mu["after"][:60]))
        print("%d mutants" % len(all_m))
        return 0
    if not all_m:
        print(report([], fmt))
        return 0
    original = {}
    for mu in all_m:
        if mu["file"] not in original:
            with open(os.path.join(addon_dir, mu["file"]), encoding="utf-8", errors="surrogateescape", newline="") as f:
                original[mu["file"]] = f.read()
    ct_py = os.path.join(ROOT, "tools", "ct.py")
    jobs = max(1, min(jobs, len(all_m)))
    STOPPING.clear()
    with tempfile.TemporaryDirectory(prefix="ct-mutate-addon-") as tmp:
        def make_work(idx):
            dest = os.path.join(tmp, "w%d" % idx)
            shutil.copytree(addon_dir, dest, ignore=shutil.ignore_patterns(".git", "__pycache__", ".venv", "build"))
            return dest
        base_work = make_work(0)
        def runner_for(work):
            cmd = [sys.executable, ct_py, "test", work]
            if client:
                cmd += ["--client", client]
            return cmd
        try:
            base = run_group(runner_for(base_work), ROOT, timeout, serial_env())
        except subprocess.TimeoutExpired:
            print("baseline ct test timed out after %ds" % timeout, file=sys.stderr)
            return 2
        if base.returncode != 0:
            print("baseline ct test failed; fix it before mutating", file=sys.stderr)
            if base.stdout:
                print(base.stdout, file=sys.stderr)
            if base.stderr:
                print(base.stderr, file=sys.stderr)
            return 2
        pool = queue.Queue()
        pool.put(base_work)
        for i in range(1, jobs):
            pool.put(make_work(i))
        results = []
        def work_one(mu):
            w = pool.get()
            try:
                state = run_one(w, original, mu, timeout, runner_for(w))
                return dict(mu, state=state)
            finally:
                pool.put(w)
        with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as ex:
            futs = [ex.submit(work_one, mu) for mu in all_m]
            for fut in concurrent.futures.as_completed(futs):
                results.append(fut.result())
        print(report(results, fmt))
        return 0


def lua_files(root, globs):
    out = []
    base = os.path.join(root, "CheckThat")
    for dirpath, dirs, files in os.walk(base):
        dirs[:] = sorted(d for d in dirs if d != "Libs")
        for fn in sorted(files):
            if fn.endswith(".lua"):
                rel = os.path.relpath(os.path.join(dirpath, fn), root).replace(os.sep, "/")
                if not globs or any(fnmatch.fnmatch(rel, g) for g in globs):
                    out.append(rel)
    return out


def mutants(root, globs=None):
    """[{id, file, line, op, before, after, start, end, text}] for every file; text is the whole mutated source."""
    out = []
    for rel in lua_files(root, globs):
        with open(os.path.join(root, rel), encoding="utf-8", errors="surrogateescape", newline="") as f:
            src = f.read()
        code = mask(src)
        for name, rx, rep in OPERATORS:
            for m in rx.finditer(code):
                new = rep(m)
                if new == m.group(0):
                    continue
                line = src.count("\n", 0, m.start()) + 1
                out.append({"file": rel, "line": line, "op": name, "before": src[m.start():m.end()].strip(), "after": new.strip(),
                            "start": m.start(), "end": m.end(), "text": src[:m.start()] + new + src[m.end():]})
    for i, mu in enumerate(out):
        mu["id"] = i
    return out


def prepare(root, dest):
    for d in COPY:
        src = os.path.join(root, d)
        if os.path.isdir(src):
            shutil.copytree(src, os.path.join(dest, d), ignore=shutil.ignore_patterns("__pycache__"))
        elif os.path.isfile(src):
            shutil.copy(src, os.path.join(dest, d))


# The process groups running now: Ctrl-C reaches only this process (each group has its own session), so main kills them.
LIVE = set()
LIVE_LOCK = threading.Lock()
STOPPING = slots.STOP  # set by kill_live: no new command starts


def kill_group(p):
    try:
        if os.name == "posix":
            os.killpg(p.pid, signal.SIGKILL)
        else:
            p.kill()
    except OSError:
        pass


def kill_live():
    """Ends every command run_group started that is still running (main calls it on Ctrl-C)."""
    STOPPING.set()
    with LIVE_LOCK:
        live = list(LIVE)
    for p in live:
        kill_group(p)


def run_group(cmd, cwd, timeout, env=None):
    with slots.slot("mutation") as held:  # the timeout starts after the wait
        return _run_group(cmd, cwd, timeout, dict(os.environ if env is None else env, **held))


def _run_group(cmd, cwd, timeout, env):
    """subprocess.run with a timeout that also ends the command's children. The runner starts luajit through sh, and killing only
    the runner would leave luajit running: the command gets its own process group and the whole group is killed on a timeout
    or a Ctrl-C."""
    kw = {"start_new_session": True} if os.name == "posix" else {}
    with LIVE_LOCK:
        if STOPPING.is_set():
            raise KeyboardInterrupt
        p = subprocess.Popen(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env, **kw)
        LIVE.add(p)
    started = time.monotonic()
    try:
        out, err = p.communicate(timeout=timeout)
    except (subprocess.TimeoutExpired, KeyboardInterrupt):
        kill_group(p)
        p.communicate()
        raise
    finally:
        with LIVE_LOCK:
            LIVE.discard(p)
    done = subprocess.CompletedProcess(cmd, p.returncode, out, err)
    done.seconds = time.monotonic() - started  # without the wait for a slot
    return done


def serial_env():
    """The suite runs its files one at a time in each worker: --jobs already runs mutants side by side."""
    return dict(os.environ, CT_JOBS="1")


def run_one(work, original, mu, timeout, runner):
    """"killed" when the suite noticed the mutant (a failing file or a crash), "survived" when every test passed, "timeout" when the
    suite ran past the timeout (not a kill: a slow machine looks the same), and
    "invalid" when luajit cannot compile the mutant (a multi-line return cut in two): that says nothing about the tests.
    work is this worker's copy of the project; the mutated file is put back before the call returns."""
    path = os.path.join(work, mu["file"])
    try:
        with open(path, "w", encoding="utf-8", errors="surrogateescape", newline="") as f:
            f.write(mu["text"])
        if subprocess.run(["luajit", "-bl", path], capture_output=True, timeout=timeout).returncode != 0:
            return "invalid"
        try:
            r = run_group(runner, work, timeout, serial_env())
        except subprocess.TimeoutExpired:
            return "timeout"
        return "killed" if r.returncode != 0 else "survived"
    finally:
        with open(path, "w", encoding="utf-8", errors="surrogateescape", newline="") as f:
            f.write(original[mu["file"]])


def report(results, fmt):
    invalid = [r for r in results if r["state"] == "invalid"]
    timeouts = [r for r in results if r["state"] == "timeout"]
    results = [r for r in results if r["state"] not in ("invalid", "timeout")]
    killed = [r for r in results if r["state"] == "killed"]
    survivors = [r for r in results if r["state"] == "survived"]
    score = (100.0 * len(killed) / len(results)) if results else 0.0
    if fmt == "json":
        row = lambda r: {k: r[k] for k in ("file", "line", "op", "before", "after")}
        return json.dumps({"run": len(results), "killed": len(killed), "survived": len(survivors), "invalid": len(invalid), "timeout": len(timeouts),
                           "score": round(score, 1), "survivors": [row(r) for r in survivors], "timeouts": [row(r) for r in timeouts]}, indent=1)
    lines = ["Mutation score: %.1f%% (%d killed of %d run, %d survived%s%s)" % (score, len(killed), len(results), len(survivors),
             ", %d timed out" % len(timeouts) if timeouts else "", ", %d skipped: did not compile" % len(invalid) if invalid else "")]
    if survivors:
        lines += ["", "Survivors (the tests passed with this change):"]
        for r in sorted(survivors, key=lambda r: (r["file"], r["line"])):
            lines.append("  %s:%d  [%s]  %s  ->  %s" % (r["file"], r["line"], r["op"], r["before"][:60], r["after"][:60]))
    if timeouts:
        lines += ["", "Timed out (neither killed nor survived; rerun with a longer --timeout):"]
        for r in sorted(timeouts, key=lambda r: (r["file"], r["line"])):
            lines.append("  %s:%d  [%s]  %s  ->  %s" % (r["file"], r["line"], r["op"], r["before"][:60], r["after"][:60]))
    return "\n".join(lines)


def unproven(results):
    """Why results say nothing about the tests, or None: no mutant ran, or most of them timed out."""
    late = sum(r["state"] == "timeout" for r in results)
    ran = sum(r["state"] in ("killed", "survived") for r in results)
    if ran == 0 or late > ran:
        return "only %d of %d mutants ran to the end, %d timed out: this run proves nothing" % (ran, len(results), late)
    return None


def changed_lua_files(root, base_ref):
    """CheckThat/*.lua files (excluding Libs/) added or modified relative to base_ref."""
    r = subprocess.run(["git", "diff", "--name-only", "-z", "--diff-filter=AM", base_ref, "--", "CheckThat/"],
                       cwd=root, capture_output=True)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.decode("utf-8", "replace").strip() or "git diff failed")
    out = []
    for raw in r.stdout.split(b"\0"):
        if not raw:
            continue
        rel = raw.decode("utf-8", "surrogateescape").replace("\\", "/")
        if rel.endswith(".lua") and not rel.startswith("CheckThat/Libs/"):
            out.append(rel)
    return sorted(out)


def export_ref(root, ref, dest):
    """Extract a git ref into dest and copy build/ from root if present (tests read build/plans/*.ct)."""
    import io, tarfile
    r = subprocess.run(["git", "archive", ref], cwd=root, capture_output=True)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.decode("utf-8", "replace").strip() or "git archive failed")
    with tarfile.open(fileobj=io.BytesIO(r.stdout), mode="r:") as tf:
        tf.extractall(dest)
    bsrc = os.path.join(root, "build")
    bdst = os.path.join(dest, "build")
    if os.path.isdir(bsrc) and not os.path.exists(bdst):
        shutil.copytree(bsrc, bdst)
    # Keep the current runner script so new runner flags (such as --addon) work when comparing against an older base.
    rsrc = os.path.join(root, "tests", "run.lua")
    rdst = os.path.join(dest, "tests", "run.lua")
    if os.path.isfile(rsrc) and os.path.isdir(os.path.dirname(rdst)):
        shutil.copy(rsrc, rdst)


def run_suite(root, ms, jobs, timeout, runner):
    """Run all mutants in ms against root. Returns (results, error_code_or_None). timeout None: measured from the unchanged runs."""
    jobs = max(1, min(jobs, len(ms)))
    original = {m["file"]: None for m in ms}
    for rel in original:
        with open(os.path.join(root, rel), encoding="utf-8", errors="surrogateescape", newline="") as f:
            original[rel] = f.read()
    with tempfile.TemporaryDirectory() as tmp:
        works = []
        try:
            for n in range(jobs):  # one copy of the project for each worker; a mutant replaces one file in it and puts it back
                w = os.path.join(tmp, "w%d" % n); os.makedirs(w); prepare(root, w); works.append(w)
            slowest = 0
            for attempt in (1, 2):  # the suite must pass on an unchanged copy, twice (a flaky test would hide survivors as kills)
                base = run_group(runner, works[0], timeout * 4 if timeout else FIRST_TIMEOUT, serial_env())
                slowest = max(slowest, base.seconds)
                if base.returncode != 0:
                    print("error: the suite fails on an unmutated copy (run make build first?):\n" + base.stdout[-1500:] + base.stderr[-500:], file=sys.stderr)
                    return None, 2
        except subprocess.TimeoutExpired:
            print("error: the unmutated suite timed out", file=sys.stderr); return None, 2
        except OSError as e:
            print("error: cannot run %s: %s" % (runner[0], e), file=sys.stderr); return None, 2
        except KeyboardInterrupt:
            kill_live(); print("stopped", file=sys.stderr); return None, 130
        if not timeout:
            timeout = max(MIN_TIMEOUT, SLOWER * slowest)
            print("unchanged suite: %.0f s, limit for each mutant: %.0f s" % (slowest, timeout), file=sys.stderr)
        free = queue.Queue()
        for w in works:
            free.put(w)
        def job(m):
            w = free.get()
            try:
                return run_one(w, original, m, timeout, runner)
            finally:
                free.put(w)
        ex = concurrent.futures.ThreadPoolExecutor(max_workers=jobs)
        try:
            states = list(ex.map(job, ms))
        except KeyboardInterrupt:
            ex.shutdown(wait=False, cancel_futures=True)
            kill_live()
            ex.shutdown(wait=True)
            print("stopped", file=sys.stderr); return None, 130
        ex.shutdown(wait=True)
    return [dict(m, state=s) for m, s in zip(ms, states)], None


def add_keys(ms):
    """Give each mutant a key that does not depend on its position in the file: the change, the text of its line and which repeat of the
    two it is. The same change to unchanged code has the same key in two revisions. ms is every mutant, before sampling."""
    seen = {}
    for m in ms:
        start = m["text"].rfind("\n", 0, m["start"]) + 1
        end = m["text"].find("\n", m["start"])
        line = m["text"][start:end if end >= 0 else None].strip()
        key = (m["file"], m["op"], m["before"], m["after"], line)
        seen[key] = seen.get(key, 0) + 1
        m["key"] = key + (seen[key],)
    return ms


def sample_mutants(ms, limit, seed):
    """A seeded sample of limit mutants from add_keys, ranked by a hash of each key. Two revisions pick the same mutants wherever their code is the
    same, so --compare-base compares like with like and a small edit changes little of the sample."""
    if not limit or limit >= len(ms):
        return ms
    ranked = sorted(ms, key=lambda m: hashlib.sha256(repr((seed, m["key"])).encode("utf-8", "surrogatepass")).digest())
    return sorted(ranked[:limit], key=lambda m: m["id"])


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--files", action="append", help="glob of CheckThat files to mutate, repeatable (default: every file but Libs)")
    p.add_argument("--changed-since", help="mutate only CheckThat/*.lua files added or modified since this git ref")
    p.add_argument("--compare-base", help="mutate changed CheckThat/*.lua files and fail if surviving count rises against this git ref")
    p.add_argument("--limit", type=int, default=0, help="run a seeded random sample of N mutants (default: all)")
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--jobs", type=int, default=os.cpu_count() or 2)
    p.add_argument("--timeout", type=float, help="seconds for the suite with one mutant (default: %d times the unchanged suite, at least %d)" % (SLOWER, MIN_TIMEOUT))
    p.add_argument("--format", choices=("md", "json"), default="md")
    p.add_argument("--list", action="store_true", help="list the mutants without running tests")
    p.add_argument("--root", default=ROOT, help="the project folder (default: this repository)")
    p.add_argument("--runner", default="luajit tests/run.lua", help="the test command, run in a copy of the project")
    a = p.parse_args(argv)
    base_ref = a.compare_base or a.changed_since
    globs = list(a.files or [])
    if base_ref:
        try:
            changed = changed_lua_files(a.root, base_ref)
        except RuntimeError as e:
            print("error: %s" % e, file=sys.stderr); return 2
        if not changed:
            print("no changed CheckThat/*.lua files since %s" % base_ref)
            return 0
        globs = changed
    ms = sample_mutants(add_keys(mutants(a.root, globs or None)), a.limit, a.seed)
    if a.list:
        for m in ms:
            print("%s:%d [%s] %s -> %s" % (m["file"], m["line"], m["op"], m["before"][:50], m["after"][:50]))
        print("%d mutants" % len(ms))
        return 0
    if not ms:
        print("no mutants for these files", file=sys.stderr); return 2
    runner = a.runner.split()
    head_res, err = run_suite(a.root, ms, a.jobs, a.timeout, runner)
    if err is not None:
        return err
    print(report(head_res, a.format))
    why = unproven(head_res)
    if why:
        print("error: " + why, file=sys.stderr); return 2
    if a.compare_base:
        survivors = {r["key"] for r in head_res if r["state"] == "survived"}
        head_survived = len(survivors)
        if head_survived == 0:
            print("Base (%s): skipped (0 survived on head)" % a.compare_base[:12])
            return 0
        with tempfile.TemporaryDirectory() as btmp:
            try:
                export_ref(a.root, a.compare_base, btmp)
            except RuntimeError as e:
                print("error: %s" % e, file=sys.stderr); return 2
            base_files = [f for f in globs if os.path.isfile(os.path.join(btmp, f))]
            base_ms = sample_mutants(add_keys(mutants(btmp, base_files)), a.limit, a.seed) if base_files else []
            # The head's survivors run first: when as many survive on the base, the rest cannot change the result.
            split = {True: [], False: []}
            for m in base_ms:
                split[m["key"] in survivors].append(m)
            base_survived, skipped = 0, 0
            for part in (split[True], split[False]):
                if base_survived >= head_survived:
                    skipped += len(part)
                elif part:
                    base_res, berr = run_suite(btmp, part, a.jobs, a.timeout, runner)
                    if berr is not None:
                        return berr
                    base_survived += sum(1 for r in base_res if r["state"] == "survived")
        print("Base (%s): %d survived%s; Head: %d survived" % (a.compare_base[:12], base_survived,
              " (%d not run: they cannot change the result)" % skipped if skipped else "", head_survived))
        if head_survived > base_survived:
            print("error: surviving mutants rose from %d to %d" % (base_survived, head_survived), file=sys.stderr)
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
