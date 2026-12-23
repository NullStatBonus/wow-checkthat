"""The page of ct check --report: offline, browser and game results of one addon, for each client. No character names."""
import json
import os

import ct

NAMES = {"era": "Classic Era", "forever": "Forever"}


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def offline(tests, client):
    if not tests or client not in tests.get("clients", []):
        return "not run", []
    c = (tests.get("confidence") or {}).get(client, {})
    total = c.get("passed", 0) + c.get("failed", 0)
    guesses = [(name, c.get(key) or []) for key, name in (("unmodeledStubs", "answers from stubs"), ("typedDefaults", "default answers"), ("guessedKeys", "guessed keys"))]
    todo = ["%s: %s" % (name, ", ".join(sorted(map(str, found))[:5])) for name, found in guesses if found]
    return "%d of %d tests passed, confidence %s" % (c.get("passed", 0), total, c.get("level", "unknown")), todo


def browser(review, client):
    cases = [c for p in (review or {}).get("plans", []) for c in (p.get("visual") or {}).get("cases", []) if c.get("client") == client]
    if not cases:
        return "not run", []
    bad = [c for c in cases if c.get("status") != "pass"]
    return "%d of %d checks passed" % (len(cases) - len(bad), len(cases)), ["browser, %s: %s" % (c.get("card"), c.get("detail") or c.get("status")) for c in bad]


def game(plan, digest, runs, client, version):
    """(text, open points) from the newest run of exactly this plan and addon version."""
    mine = [r for r in runs.values() if r.get("addon") == plan.get("addon") and r.get("client") == ct.CLIENT_ALIAS[client]]
    same = [r for r in mine if r.get("planDigest") == digest and r.get("targetVersion") == version]
    if not same:
        return "not run" + (" (a run of another plan or addon version exists)" if mine else ""), []
    run = max(same, key=lambda r: r.get("started") or 0)
    steps = run.get("steps") or {}
    results = {sid: ct.classify(steps.get(sid)) for sid in run.get("order") or []}
    good = [sid for sid, (result, _) in results.items() if result == "pass"]
    return ("%d of %d cards passed on build %s" % (len(good), len(results), run.get("build") or "unknown"),
            ["game, %s: %s" % (sid, result) for sid, (result, _) in results.items() if result != "pass"])


def page(addon, plans, tocs, tests, review, runs, stopped=None):
    """plans: [(plan, digest)]. stopped: the stage of ct check that failed."""
    clients = [c for c in NAMES if c in tocs]
    versions = {c: ct.toc_version_raw(tocs[c]["toc"]) or "unknown" for c in clients}
    name = os.path.basename(os.path.abspath(addon))
    out = ["# %s %s — test report" % (name, " / ".join(sorted(set(versions.values())))), ""]
    out += ["**ct check stopped at %s.** Later stages did not run." % stopped if stopped else "ct check passed.", ""]
    out += ["| Stage | " + " | ".join(NAMES[c] for c in clients) + " |", "| --- |" + " --- |" * len(clients)]
    todo = {c: [] for c in clients}

    def row(label, cell):
        cells = []
        for c in clients:
            text, points = cell(c)
            cells.append(text)
            todo[c] += points
        out.append("| %s | %s |" % (label, " | ".join(x.replace("|", "\\|") for x in cells)))

    row("Offline", lambda c: offline(tests, c))
    row("Browser", lambda c: browser(review, c))
    for plan, digest in plans:
        row("In game: %s" % str(plan.get("title") or plan.get("addon")).replace("|", "\\|"), lambda c, p=plan, d=digest: game(p, d, runs, c, versions[c]))
    if not plans:
        out.append("| In game |" + (" not run |" if stopped else " no plan |") * len(clients))
    points = ["- %s: %s" % (NAMES[c], p) for c in clients for p in todo[c]]
    out += ["", "## Open points", ""] + (points or ["None."])
    out += ["", "Offline and browser results come from a simulated client. Only the game rows are results from the game."]
    return "\n".join(out) + "\n"
