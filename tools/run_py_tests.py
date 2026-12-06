#!/usr/bin/env python3
"""Run the Python tests (tools/test_*.py) in parallel, one process for each shard of test classes. Standard library only.

  .venv/bin/python tools/run_py_tests.py [-j N] [--fast] [--list] [test-id ...]

Each test class runs whole in one process, so a class keeps its own set-up and its tests do not change. The classes are
dealt into N shards by their last measured time (build/py-test-times.json, written by each run), or by test count when
there is none. A shard prints its output as one block, and only when it failed; the end shows the same totals and the
same exit code as 'python -m unittest discover -s tools -p test_*.py'.

--fast skips every test that starts luajit or make (a SkipTest where the test calls subprocess), for make test-fast.
Test ids (module.Class or module.Class.test_name) limit the run. -j defaults to the number of cores, at most 8 (CT_JOBS).
"""
import argparse, io, json, os, subprocess, sys, tempfile, time, unittest
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TESTS = os.environ.get("CT_PY_TEST_DIR") or HERE  # tools/test_run_py_tests.py points it at a folder of its own tests
TIMES = os.path.join(ROOT, "build", "py-test-times.json")
MAX_JOBS = 8
SLOW_COMMANDS = ("luajit", "make")


def cases(suite):
    for item in suite:
        if isinstance(item, unittest.TestSuite):
            yield from cases(item)
        else:
            yield item


def discover():
    """{ 'module.Class': [test ids] } for every test in tools/test_*.py."""
    sys.path.insert(0, TESTS)
    found = {}
    for case in cases(unittest.TestLoader().discover(TESTS, pattern="test_*.py", top_level_dir=TESTS)):
        tid = case.id()
        found.setdefault(tid.rsplit(".", 1)[0], []).append(tid)
    return found


def skip_slow_commands():
    """--fast: a test that starts luajit or make is skipped, not run."""
    real = subprocess.Popen.__init__

    def init(self, args, *a, **kw):
        first = args if isinstance(args, str) else (args[0] if args else "")
        if os.path.basename(str(first).split()[0] if isinstance(first, str) else str(first)) in SLOW_COMMANDS:
            raise unittest.SkipTest("starts " + os.path.basename(str(first)) + " (skipped by --fast)")
        real(self, args, *a, **kw)

    subprocess.Popen.__init__ = init


class Timed(unittest.TextTestResult):
    def startTest(self, test):
        self._t0 = time.time()
        super().startTest(test)

    def stopTest(self, test):
        super().stopTest(test)
        key = test.id().rsplit(".", 1)[0]
        self.times[key] = self.times.get(key, 0) + time.time() - self._t0


def worker(names, out_path, fast):
    sys.path.insert(0, TESTS)
    os.chdir(ROOT)
    if fast:
        skip_slow_commands()
    Timed.times = {}
    runner = unittest.TextTestRunner(stream=sys.stderr, verbosity=1, resultclass=Timed)
    suite = unittest.TestLoader().loadTestsFromNames(names)
    result = runner.run(suite)
    with open(out_path, "w") as fh:
        json.dump({"run": result.testsRun, "failures": len(result.failures), "errors": len(result.errors),
                   "skipped": len(result.skipped), "unexpected": len(result.unexpectedSuccesses), "times": Timed.times}, fh)
    return 0


def deal(classes, weight, n):
    """Longest first into the lightest shard."""
    shards = [[0, []] for _ in range(n)]
    for name in sorted(classes, key=lambda c: -weight(c)):
        lightest = min(shards, key=lambda s: s[0])
        lightest[0] += weight(name)
        lightest[1].append(name)
    return [s[1] for s in shards if s[1]]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("-j", type=int, default=int(os.environ.get("CT_JOBS") or 0) or None)
    ap.add_argument("--fast", action="store_true")
    ap.add_argument("--list", action="store_true", help="print the shards and stop")
    ap.add_argument("--worker", nargs="+", help=argparse.SUPPRESS)
    ap.add_argument("--out", help=argparse.SUPPRESS)
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    if a.worker:
        return worker(a.worker, a.out, a.fast)

    jobs = a.j or min(os.cpu_count() or 2, MAX_JOBS)
    found = discover()
    if a.ids:
        # a class id runs the class; a test id runs that test (its class runs alone for it)
        picked = {}
        for tid in a.ids:
            hit = {c: [t for t in ts if t == tid or t.startswith(tid + ".")] for c, ts in found.items()}
            for c, ts in hit.items():
                if ts:
                    picked.setdefault(c, []).extend(ts)
        if not picked:
            print("no tests match", " ".join(a.ids)); return 1
        found = picked
    try:
        with open(TIMES) as fh:
            times = json.load(fh)
    except (OSError, ValueError):
        times = {}
    weight = lambda c: times.get(c) or 0.01 * len(found[c])
    shards = deal(list(found), weight, jobs)
    if a.list:
        for i, s in enumerate(shards, 1):
            print("shard %d: %d classes, %d tests" % (i, len(s), sum(len(found[c]) for c in s)))
        return 0

    start = time.time()
    tmp = tempfile.mkdtemp()
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")

    def run(item):
        i, classes = item
        out = os.path.join(tmp, "shard%d.json" % i)
        # a test id (module.Class.test) runs by name; a class runs whole
        names = [t for c in classes for t in (found[c] if a.ids else [c])]
        cmd = [sys.executable, os.path.abspath(__file__), "--worker"] + names + ["--out", out] + (["--fast"] if a.fast else [])
        p = subprocess.run(cmd, cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        try:
            with open(out) as fh:
                res = json.load(fh)
        except (OSError, ValueError):
            res = None
        return i, p.returncode, p.stdout, res

    total = {"run": 0, "failures": 0, "errors": 0, "skipped": 0, "unexpected": 0}
    crashed = 0
    new_times = dict(times)
    with ThreadPoolExecutor(max_workers=len(shards) or 1) as pool:
        for i, code, text, res in pool.map(run, list(enumerate(shards, 1))):
            if res is None:
                crashed += 1
                print("shard %d: the test process stopped without a result (exit %d)\n%s" % (i, code, text))
                continue
            for k in total:
                total[k] += res[k]
            new_times.update(res["times"])
            if code != 0 or res["failures"] or res["errors"]:
                print("---- shard %d: %d failure(s), %d error(s) ----\n%s" % (i, res["failures"], res["errors"], text))
    if not a.ids and not a.fast and TESTS == HERE:  # a fast run skips the slow classes: its times would unbalance the next full run
        try:
            os.makedirs(os.path.dirname(TIMES), exist_ok=True)
            with open(TIMES, "w") as fh:
                json.dump({k: round(v, 3) for k, v in new_times.items()}, fh, indent=0, sort_keys=True)
        except OSError:
            pass
    bad = total["failures"] + total["errors"] + crashed
    extras = ", ".join(x for x in ("failures=%d" % total["failures"] if total["failures"] else "", "errors=%d" % total["errors"] if total["errors"] else "",
                                   "skipped=%d" % total["skipped"] if total["skipped"] else "") if x)
    print("\nRan %d tests in %.3fs (%d processes)\n" % (total["run"], time.time() - start, len(shards)))
    print(("FAILED" if bad else "OK") + (" (%s)" % extras if extras else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
