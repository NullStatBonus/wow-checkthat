#!/usr/bin/env python3
"""Run the Python tests (tools/test_*.py) in parallel, one process for each shard of test classes. Standard library only.

  .venv/bin/python tools/run_py_tests.py [-j N] [--shard I/N] [--fast] [--list] [test-id ...]

Classes run whole unless they opt into independent method scheduling with parallel_methods = True. The units are
dealt into N shards by their last measured time (build/py-test-times.json, written by each run), or by test count when
there is none. A shard prints its output as one block, and only when it failed; the end shows the same totals and the
same exit code as 'python -m unittest discover -s tools -p test_*.py'.

--fast skips every test that starts luajit or make, for make test-py-fast. The shard puts a folder first on PATH whose luajit and make
only note that they were started and fail; a test that started one (itself, through a shell string, or through a child process such
as tools/ct.py) is reported skipped, whatever it did with the failure. A direct subprocess call of luajit or make raises SkipTest at
once. A command named by its full path (/usr/bin/make) is not caught: name it by PATH.
Test ids (module.Class or module.Class.test_name) limit the run. -j defaults to the number of cores, at most 8 (CT_JOBS).
Each shard also waits for a test slot, which all runs on this computer share (tools/slots.py).
"""
import argparse, io, json, os, subprocess, sys, tempfile, time, unittest
from concurrent.futures import ThreadPoolExecutor, as_completed

import slots

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TESTS = os.environ.get("CT_PY_TEST_DIR") or HERE  # tools/test_run_py_tests.py points it at a folder of its own tests
TIMES = os.path.join(ROOT, "build", "py-test-times.json")
MAX_JOBS = 8
SLOW_COMMANDS = ("luajit", "make")
FAST_MARK = "CT_PY_FAST_MARK"  # --fast: the file the PATH stand-ins write to when a test starts one


def cases(suite):
    for item in suite:
        if isinstance(item, unittest.TestSuite):
            yield from cases(item)
        else:
            yield item


def scheduling_key(case):
    return case.id() if getattr(case, "parallel_methods", False) else case.id().rsplit(".", 1)[0]


def discover():
    """({ 'module.Class': [test ids] } for every test in tools/test_*.py, [(id, error text)] for each module that failed to load).
    unittest discover turns a module it cannot import into a _FailedTest; it cannot be loaded again by name in a shard, so it is
    reported here, as unittest discover reports it: an error."""
    sys.path.insert(0, TESTS)
    found, broken = {}, []
    for case in cases(unittest.TestLoader().discover(TESTS, pattern="test_*.py", top_level_dir=TESTS)):
        tid = case.id()
        if type(case).__name__ == "_FailedTest":
            err = getattr(case, "_exception", None)
            broken.append((tid, "".join(__import__("traceback").format_exception_only(type(err), err)) if isinstance(err, BaseException) else str(err)))
            continue
        found.setdefault(scheduling_key(case), []).append(tid)
    return found, broken


def skip_slow_commands(mark):
    """--fast: a test that starts luajit or make is skipped, not run. Stand-ins on PATH catch a start through a shell or a child
    process; a direct call raises SkipTest at once. The mark file says a stand-in ran (Fast.stopTest reads it)."""
    shims = tempfile.mkdtemp()
    for name in SLOW_COMMANDS:
        path = os.path.join(shims, name)
        with open(path, "w") as fh:
            fh.write('#!/bin/sh\necho %s >> "$%s"\necho "%s: not run (skipped by --fast)" >&2\nexit 127\n' % (name, FAST_MARK, name))
        os.chmod(path, 0o755)
    os.environ["PATH"] = shims + os.pathsep + os.environ.get("PATH", "")
    os.environ[FAST_MARK] = mark
    real = subprocess.Popen.__init__

    def init(self, args, *a, **kw):
        first = args if isinstance(args, str) else (args[0] if args else "")
        first = str(first).split()[0] if isinstance(first, str) and first.split() else str(first)
        if os.path.basename(first) in SLOW_COMMANDS:
            with open(mark, "a") as fh:
                fh.write(os.path.basename(first) + "\n")
            raise unittest.SkipTest("starts " + os.path.basename(first) + " (skipped by --fast)")
        real(self, args, *a, **kw)

    subprocess.Popen.__init__ = init


def started_slow(mark):
    """The slow commands a test started since the mark was last read (and clears it)."""
    try:
        with open(mark) as fh:
            names = sorted(set(fh.read().split()))
        os.remove(mark)
        return names
    except OSError:
        return []


class Timed(unittest.TextTestResult):
    mark = None  # --fast: the stand-ins' mark file

    def startTest(self, test):
        self.ids.append(test.id())
        self._t0 = time.time()
        super().startTest(test)

    def _slow(self, test, outcome, *rest):
        names = started_slow(self.mark) if self.mark else []
        if names:  # it started luajit or make: skipped, whether it failed, passed or caught the SkipTest
            return super().addSkip(test, "starts " + " and ".join(names) + " (skipped by --fast)")
        return outcome(test, *rest)

    def addSuccess(self, test): return self._slow(test, super().addSuccess)
    def addFailure(self, test, err): return self._slow(test, super().addFailure, err)
    def addError(self, test, err): return self._slow(test, super().addError, err)
    def addExpectedFailure(self, test, err): return self._slow(test, super().addExpectedFailure, err)
    def addUnexpectedSuccess(self, test): return self._slow(test, super().addUnexpectedSuccess)

    def addSkip(self, test, reason):
        if self.mark:
            started_slow(self.mark)
        return super().addSkip(test, reason)

    def stopTest(self, test):
        super().stopTest(test)
        key = scheduling_key(test)
        self.times[key] = self.times.get(key, 0) + time.time() - self._t0


def worker(names, out_path, fast):
    sys.path.insert(0, TESTS)
    os.chdir(ROOT)
    Timed.mark = None
    if fast:
        Timed.mark = out_path + ".slow"
        skip_slow_commands(Timed.mark)
    Timed.times = {}
    Timed.ids = []
    runner = unittest.TextTestRunner(stream=sys.stderr, verbosity=1, resultclass=Timed)
    suite = unittest.TestLoader().loadTestsFromNames(names)
    result = runner.run(suite)
    with open(out_path, "w") as fh:
        json.dump({"run": result.testsRun, "failures": len(result.failures), "errors": len(result.errors),
                   "skipped": len(result.skipped), "unexpected": len(result.unexpectedSuccesses), "times": Timed.times,
                   "ids": Timed.ids, "skips": [(test.id(), reason) for test, reason in result.skipped]}, fh)
    return 0


def finished(pending):
    try:
        yield from as_completed(pending)
    except KeyboardInterrupt:  # Ctrl-C: the shards that wait never start
        slots.STOP.set()
        for future in pending:
            future.cancel()
        raise


def deal(classes, weight, n):
    """Longest first into the lightest shard."""
    shards = [[0, []] for _ in range(n)]
    for name in sorted(classes, key=lambda c: -weight(c)):
        lightest = min(shards, key=lambda s: s[0])
        lightest[0] += weight(name)
        lightest[1].append(name)
    return [s[1] for s in shards if s[1]]


# Approximate seconds from the slowest independent methods on a clean checkout.
# These affect scheduling only. Cross-machine partitions never use local timings.
COLD_SECONDS = {
    "test_corpus_scan.SeededTest.test_both_clients_detect_every_defect_at_one_and_two_workers": 90,
    "test_corpus_scan.SeededTest.test_seeded_report_requires_providers_for_the_control_and_each_fault": 25,
    "test_corpus_scan.SeededTest.test_seed_workers_overlap_distinct_faults_and_keep_one_process_per_slot": 14,
    "test_verify_addon.Verification.test_verification_requires_handled_errors_to_fail": 49,
    "test_verify_addon.Verification.test_offline_block_forces_verification_errors": 42,
    "test_verify_addon.Verification.test_calibration_bundles_need_actual_observations_for_live_credit": 12,
}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("-j", type=int, default=int(os.environ.get("CT_JOBS") or 0) or None)
    ap.add_argument("--fast", action="store_true")
    ap.add_argument("--shard", help="run partition I/N before scheduling local workers (1-based)")
    ap.add_argument("--list", action="store_true", help="print the shards and stop")
    ap.add_argument("--worker", nargs="+", help=argparse.SUPPRESS)
    ap.add_argument("--out", help=argparse.SUPPRESS)
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    if a.worker:
        return worker(a.worker, a.out, a.fast)

    jobs = a.j or min(os.cpu_count() or 2, MAX_JOBS)
    found, broken = discover()
    if a.ids:
        # a class id runs the class; a test id runs that test (its class runs alone for it)
        picked, missing = {}, []
        # a module that did not load has the id unittest.loader._FailedTest.<module>
        broken = [b for b in broken if any((t + ".").startswith(b[0].split("_FailedTest.")[-1] + ".") for t in a.ids)]
        for tid in a.ids:
            hit = {c: [t for t in ts if t == tid or t.startswith(tid + ".")] for c, ts in found.items()}
            for c, ts in hit.items():
                if ts:
                    picked.setdefault(c, []).extend(ts)
            if not any(hit.values()):
                missing.append(tid)
        if missing:  # one good name must not hide a name that ran nothing
            for tid, err in broken:
                print("%s failed to load:\n%s" % (tid, err))
            print("no tests match", " ".join(missing)); return 1
        found = picked
    def cold(unit):
        return COLD_SECONDS.get(unit, len(found[unit]))

    if a.shard is not None:
        i, _, n = a.shard.partition("/")
        if not (i.isdecimal() and n.isdecimal() and 1 <= int(i) <= int(n) <= len(found)):
            ap.error("--shard needs I/N with 1 <= I <= N <= number of test units")
        selection = deal(sorted(found), cold, int(n))[int(i) - 1]
        found = {unit: found[unit] for unit in selection}
    try:
        with open(TIMES) as fh:
            times = json.load(fh)
    except (OSError, ValueError):
        times = {}
    # A newly split class may have a previous class time but no method timings yet.
    counts = {}
    for unit, ids in found.items():
        if unit == ids[0]:
            cls = unit.rsplit(".", 1)[0]
            counts[cls] = counts.get(cls, 0) + 1

    def weight(unit):
        if times.get(unit):
            return times[unit]
        if not times or unit in COLD_SECONDS:
            return cold(unit)
        cls = unit.rsplit(".", 1)[0]
        if cls in counts and times.get(cls):
            return times[cls] / counts[cls]
        return 0.01 * len(found[unit])

    # Smaller shards give a slot back sooner, so another run on this computer gets its turn.
    sharing = slots.setting() != 0
    if sharing and not a.j:
        jobs = min(jobs, slots.limit())
    shards = deal(list(found), weight, jobs * 3 if sharing else jobs)
    if a.list:
        for i, s in enumerate(shards, 1):
            print("shard %d: %d units, %d tests" % (i, len(s), sum(len(found[c]) for c in s)))
        return 0

    start = time.time()
    tmp = tempfile.mkdtemp()
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
    env.setdefault("CT_TEST_LEVEL", "9")  # the tests written for level 9 stay there when the newest level rises (#1129)

    def run(item):
        i, classes = item
        out = os.path.join(tmp, "shard%d.json" % i)
        # a test id (module.Class.test) runs by name; a class runs whole
        names = [t for c in classes for t in (found[c] if a.ids else [c])]
        cmd = [sys.executable, os.path.abspath(__file__), "--worker"] + names + ["--out", out] + (["--fast"] if a.fast else [])
        with slots.slot("Python tests") as held:
            p = subprocess.run(cmd, cwd=ROOT, env=dict(env, **held), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        try:
            with open(out) as fh:
                res = json.load(fh)
        except (OSError, ValueError):
            res = None
        if res is not None:
            expected = sorted(t for c in classes for t in found[c])
            actual = sorted(res["ids"])
            if actual != expected:
                p.stdout += "\nUnexpected test selection: missing %s, extra %s\n" % (
                    sorted(set(expected) - set(actual)), sorted(set(actual) - set(expected)))
                res["errors"] += 1
        return i, p.returncode, p.stdout, res

    total = {"run": 0, "failures": 0, "errors": 0, "skipped": 0, "unexpected": 0}
    crashed = 0
    for tid, err in broken:  # a module that does not import: one error, as unittest discover counts it
        total["run"] += 1
        total["errors"] += 1
        print("---- %s: the module failed to load ----\n%s" % (tid, err))
    new_times = dict(times)
    with ThreadPoolExecutor(max_workers=min(jobs, len(shards)) or 1) as pool:
        pending = [pool.submit(run, item) for item in enumerate(shards, 1)]
        for future in finished(pending):
            i, code, text, res = future.result()
            if res is None:
                crashed += 1
                print("shard %d: the test process stopped without a result (exit %d)\n%s" % (i, code, text), flush=True)
                continue
            for k in total:
                total[k] += res[k]
            if not a.fast:
                for test, reason in res["skips"]:
                    print("skip %s %s" % (test, json.dumps(reason)))
            new_times.update(res["times"])
            if code != 0 and not (res["failures"] or res["errors"] or res["unexpected"]):
                crashed += 1  # it wrote its result, then exited with an error (an exit handler, a thread): the run fails
                print("---- shard %d: exited %d after its tests ----\n%s" % (i, code, text), flush=True)
            elif code != 0 or res["failures"] or res["errors"] or res["unexpected"]:
                print("---- shard %d: %d failure(s), %d error(s), %d unexpected success(es) ----\n%s" % (i, res["failures"], res["errors"], res["unexpected"], text), flush=True)
    if not a.ids and not a.shard and not a.fast and TESTS == HERE:  # partial timings would unbalance the next full run
        try:
            os.makedirs(os.path.dirname(TIMES), exist_ok=True)
            with open(TIMES, "w") as fh:
                json.dump({k: round(v, 3) for k, v in new_times.items()}, fh, indent=0, sort_keys=True)
        except OSError:
            pass
    bad = total["failures"] + total["errors"] + total["unexpected"] + crashed  # unittest fails a run with an unexpected success too
    extras = ", ".join(x for x in ("failures=%d" % total["failures"] if total["failures"] else "", "errors=%d" % total["errors"] if total["errors"] else "",
                                   "skipped=%d" % total["skipped"] if total["skipped"] else "",
                                   "unexpected successes=%d" % total["unexpected"] if total["unexpected"] else "") if x)
    print("\nRan %d tests in %.3fs (%d processes)\n" % (total["run"], time.time() - start, min(jobs, len(shards))))
    print(("FAILED" if bad else "OK") + (" (%s)" % extras if extras else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
