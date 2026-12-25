#!/usr/bin/env python3
"""Report a red main as one GitHub issue, and close it when main is green again (#1082, #1083).

Runs in the report job of .github/workflows/ci.yml after a push to main, and of ui-source.yml after a scheduled run. Reads the jobs
of the current run through the gh command. REPORT_WHAT names the run in the issue. REPORT_JOBS lists the job names to read: a
name matches with its matrix part, and the first one must be in the run.
"""
import json
import os
import re
import subprocess

WHAT = "The full suite"
JOBS = "suites checks"
LABELS = ["bug", "area: tools"]
LIMIT = 40
CONTROL = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]|[\x00-\x08\x0b-\x1f\x7f]")
# tests/run.lua and the test files print "FAIL  name", unittest prints "FAIL: name" and "ERROR: name". A job log puts a time first.
FAILURE = re.compile(r"^(?:\d{4}-\S+Z )?\s*((?:FAIL|ERROR):?\s+\S.*)$")


def failures(log):
    """The failure lines of a job log, each once, safe to put in a Markdown code block."""
    found = []
    for line in log.splitlines():
        match = FAILURE.match(CONTROL.sub("", line))
        if match:
            text = " ".join(match.group(1).replace("`", "'").split())[:200]
            if text not in found:
                found.append(text)
    return found


def gh(*args, body=None):
    done = subprocess.run(["gh", *args], input=body, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if done.returncode:
        raise RuntimeError(f"gh {args[0]} failed: {done.stderr.strip()}")
    return done.stdout


def job_failures(call, repo, job):
    """An unreadable log must not stop the report."""
    try:
        # gh refuses to print a log with color codes without this flag.
        return failures(call("api", "--allow-escape-sequences", f"repos/{repo}/actions/jobs/{job}/logs"))
    except RuntimeError as err:
        print(err)
        return []


def report_text(what, sha, url, broken):
    lines = [f"{what} failed on `main` at {sha}. [Open the run]({url})."]
    for name, found in broken:
        shown = found[:LIMIT] or ["No failed test found in the log. Open the run."]
        if len(found) > LIMIT:
            shown.append(f"and {len(found) - LIMIT} more")
        lines += ["", f"**{name}**", "```text", *shown, "```"]
    return "\n".join(lines + ["", "This issue closes by itself when `main` passes again."])


def affected_text(base, broken):
    """What make test-affected would have missed (#1087, a trial until 2027-01-21). A fault here must not stop the report."""
    try:
        import affected  # it needs the Python tools, which only a red run installs
        results = {name: affected.missed(base, found) for name, found in broken}
    except (Exception, SystemExit) as err:
        return f"`make test-affected` was not compared: {type(err).__name__}."
    if None in results.values():
        return "`make test-affected` was not compared: no record."
    names = ", ".join(f"`{t}`" for missed, _ in results.values() for t in missed)
    text = f"Compared with {base}, `make test-affected` " + (f"would have missed: {names}." if names else "missed no failed test that the logs name.")
    unread = [name for name, (_, named) in results.items() if not named]
    return text + (f" No test name found, so not compared: {', '.join(unread)}." if unread else "")


def main(env=os.environ, call=gh):
    repo, run, sha = env["GITHUB_REPOSITORY"], env["GITHUB_RUN_ID"], env["GITHUB_SHA"]
    attempt = env.get("GITHUB_RUN_ATTEMPT", "1")
    url = f"{env.get('GITHUB_SERVER_URL', 'https://github.com')}/{repo}/actions/runs/{run}"
    jobs = json.loads(call("api", f"repos/{repo}/actions/runs/{run}/attempts/{attempt}/jobs?per_page=100"))["jobs"]
    # The jobs this one waits for. The required check "test" only repeats their results.
    what, wanted = env.get("REPORT_WHAT") or WHAT, (env.get("REPORT_JOBS") or JOBS).split()
    title = f"{what} fails on main"
    jobs = [j for j in jobs if j["name"].split(" (")[0] in wanted]
    if not any(j["name"].split(" (")[0] == wanted[0] for j in jobs):
        raise SystemExit(f"main_report: this run has no {wanted[0]} jobs, so it proves nothing")
    # A job that ran out of time ends as "cancelled". A run that a newer merge cancels never gets here.
    broken = [(j["name"], job_failures(call, repo, j["id"])) for j in jobs if j["conclusion"] != "success"]
    # Only an issue this job opened: anyone can file one with the same title.
    mine = json.loads(call("api", f"repos/{repo}/issues?state=open&creator=app/github-actions&per_page=100"))
    number = next((str(i["number"]) for i in mine if i["title"] == title and "pull_request" not in i), None)
    if broken:
        text = report_text(what, sha, url, broken)
        if env.get("AFFECTED_BASE"):
            text += "\n\n" + affected_text(env["AFFECTED_BASE"], broken)
        if number:
            call("issue", "comment", number, "-R", repo, "--body-file", "-", body=text)
        else:
            labels = [part for label in LABELS for part in ("--label", label)]
            call("issue", "create", "-R", repo, "--title", title, *labels, "--body-file", "-", body=text)
        print(text)
    elif number:
        call("issue", "close", number, "-R", repo, "--comment", f"`main` passes again at {sha}. [Open the run]({url}).")
        print(f"closed #{number}")
    else:
        print("main is green")


if __name__ == "__main__":
    main()
