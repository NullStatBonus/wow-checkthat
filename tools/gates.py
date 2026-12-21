#!/usr/bin/env python3
"""Change gates: the facts the rules in policy/gates.rego read, the verification stamp and the Claude Code hook. Standard library
only (Python 3.9).

  python3 tools/gates.py facts [-o FILE]       print the facts of the change against its base (JSON)
  python3 tools/gates.py check                 write build/gate-facts.json and run conftest on it (make gates)
  python3 tools/gates.py tree                  print the tree of the working copy (make verify reads it before the run)
  python3 tools/gates.py stamp --test N --check N --tree T
                                               write build/verify.json when both exit codes are 0 and the tree is still T,
                                               else remove it (make verify)
  python3 tools/gates.py hook                  PreToolUse hook: read the tool call on stdin, gate git commit, push and tag
  python3 tools/gates.py pre-push              git pre-push hook (make hooks): the rules and the stamp for each ref the push sends

The base is $GATE_BASE, else git merge-base HEAD origin/main. Values after the change come from the index, so staged files count
and unstaged edits do not.
"""
import argparse, json, os, re, shutil, subprocess, sys, tempfile, time

TOCS = ("CheckThat/CheckThat_Vanilla.toc", "CheckThat/CheckThat_Camelot.toc")
FACTS = os.path.join("build", "gate-facts.json")
STAMP = os.path.join("build", "verify.json")
INSTALL = "conftest is not installed. Install it (macOS: brew install conftest; else https://www.conftest.dev/install/) and retry."


class GateError(Exception):
    pass


# The hook's whole budget in seconds: its own checks and every hand-off to another copy share it, so the hook ends before the
# timeout in .claude/settings.json (120 s), after which Claude Code would go on without the gate. A copy that another copy runs
# gets the same deadline (GATES_DEADLINE, seconds since the epoch). None outside the hook (make gates, make verify).
BUDGET = 90
DEADLINE = None


def remaining():
    """The seconds left before the hook's deadline (a subprocess timeout), or None when there is no deadline. Raises
    subprocess.TimeoutExpired when the time is up, so the hook blocks."""
    if DEADLINE is None:
        return None
    left = DEADLINE - time.time()
    if left <= 0:
        raise subprocess.TimeoutExpired("gates", BUDGET)
    return left


def git(root, *args, ok=(0,)):
    p = subprocess.run(["git", "-C", root] + list(args), stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=remaining())
    if p.returncode not in ok:
        raise GateError("git %s failed: %s" % (" ".join(args), p.stderr.strip()))
    return p.stdout


def paths(root, *args):
    """The paths git args prints, read with -z after the subcommand, so a name with non-ASCII bytes comes back as written and not
    quoted (#455)."""
    return [p for p in git(root, args[0], "-z", *args[1:]).split("\0") if p]


def toplevel(cwd):
    return git(cwd, "rev-parse", "--show-toplevel").strip()


def show(root, rev, path):
    """The text of path at rev (a commit, or "" for the index), or None when it is not there."""
    p = subprocess.run(["git", "-C", root, "show", "%s:%s" % (rev, path)], stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=remaining())
    return p.stdout.decode("utf-8", "replace") if p.returncode == 0 else None


def base_of(root):
    base = os.environ.get("GATE_BASE") or git(root, "merge-base", "HEAD", "origin/main").strip()
    return git(root, "rev-parse", "--verify", base + "^{commit}").strip()


def toc_version(text):
    m = text and re.search(r"^## Version:\s*(\S+)", text, re.M)
    return m.group(1) if m else None


def vtuple(v):
    return tuple(int(n) for n in re.findall(r"\d+", v or "")[:3]) or None


# Schemas ------------------------------------------------------------------------------------------------------------------

def pointer(parts):
    return "".join("/" + str(p).replace("~", "~0").replace("/", "~1") for p in parts)


# keywords whose value maps names to schemas (the names are property names, not keywords), one schema, or a list of schemas
SCHEMA_MAPS = ("properties", "$defs", "definitions", "patternProperties")
SCHEMA_ONE = ("items", "additionalItems", "additionalProperties", "unevaluatedProperties", "contains", "propertyNames", "not", "if", "then", "else")
SCHEMA_LISTS = ("allOf", "anyOf", "oneOf", "prefixItems")
OPEN_BY_DEFAULT = ("additionalProperties", "unevaluatedProperties")  # absent means true


ANNOTATIONS = {"title", "description", "$comment", "default", "examples", "deprecated", "readOnly", "writeOnly"}


def accepts_anything(schema):
    """True for true, {} and a schema that holds only annotations (keywords that never reject a value)."""
    return schema is True or isinstance(schema, dict) and set(schema) <= ANNOTATIONS


def schema_changes(old, new, path=()):
    """[(kind, JSON pointer)] for each property or definition removed, each type changed (a boolean schema in place of an object
    schema too), each name added to required, and each schema that accepted anything (true, or an absent additionalProperties or
    unevaluatedProperties) and now limits it (#457): a reader that ignores unknown keys would reject a writer's new key. It walks
    by schema position: the keys under properties and $defs are names."""
    if not isinstance(old, dict):
        return [("tightened", pointer(path))] if old is True and not accepts_anything(new) else []
    if not isinstance(new, dict):
        return [("retyped", pointer(path))]
    out = []
    if old.get("type") != new.get("type") and "type" in old:
        out.append(("retyped", pointer(path + ("type",))))
    if isinstance(old.get("required"), list) or isinstance(new.get("required"), list):
        had = set(old.get("required") or [])
        out += [("newly_required", pointer(path + ("required", n))) for n in (new.get("required") or []) if n not in had]
    for key in OPEN_BY_DEFAULT:
        if key not in old and key in new:
            out += schema_changes(True, new[key], path + (key,))
    for key in sorted(old):
        if key in SCHEMA_MAPS and isinstance(old[key], dict):
            kept = new[key] if isinstance(new.get(key), dict) else {}
            for name in sorted(old[key]):
                if name in kept:
                    out += schema_changes(old[key][name], kept[name], path + (key, name))
                else:
                    out.append(("removed", pointer(path + (key, name))))
        elif key in SCHEMA_ONE and key in new:
            out += schema_changes(old[key], new[key], path + (key,))
        elif key in SCHEMA_LISTS and isinstance(old[key], list) and isinstance(new.get(key), list):
            for i, (a, b) in enumerate(zip(old[key], new[key])):
                out += schema_changes(a, b, path + (key, i))
    return out


def schema_facts(root, base):
    out = []
    names = set()
    for rev in (base, ""):
        for line in paths(root, "ls-tree" if rev else "ls-files", *(["--name-only", rev, "schema/"] if rev else ["schema/"])):
            if re.fullmatch(r"schema/[^/]+\.json", line):
                names.add(line)
    for name in sorted(names):
        old, new = show(root, base, name), show(root, "", name)
        if old is None:
            continue
        if new is None:
            out.append({"file": name, "kind": "removed", "pointer": ""})
            continue
        try:
            changes = schema_changes(json.loads(old), json.loads(new))
        except ValueError as e:
            raise GateError("%s is not valid JSON: %s" % (name, e))
        out += [{"file": name, "kind": k, "pointer": p} for k, p in changes]
    return out


# Changelog ----------------------------------------------------------------------------------------------------------------

PREFIX = re.compile(r"^- (New|Changed|Fixed|Removed):\s*")
# a sentence ends at ". " before an upper-case letter, a digit, "/", a quote or a code span, so "1.3.0 is" and "1.3.0." inside a
# sentence stay whole; "e.g." and "i.e." do not end one
SENTENCE_END = re.compile(r"(?<=[.!?])\s+(?=[A-Z0-9/\"'\x60])")
ABBREVIATION = re.compile(r"\b(?:e\.g|i\.e)\.$", re.I)


def headings(text):
    return re.findall(r"^## (\S+)", text or "", re.M)


def sentences(text):
    out = []
    for s in SENTENCE_END.split(text.replace("**", "").strip()):
        if out and ABBREVIATION.search(out[-1]):
            out[-1] += " " + s
        elif s:
            out.append(s)
    return out


def changelog_facts(root, base, changed):
    """Each line of each new section is an entry ("- " bullet, with its prefix and sentences) or other (anything else); a new
    section without a line is empty."""
    old, new = show(root, base, "CHANGELOG.md"), show(root, "", "CHANGELOG.md") or ""
    had = set(headings(old))
    added = [h for h in headings(new) if h not in had]
    top = headings(new)[0] if headings(new) else None
    entries, other, empty = [], [], []
    parts = re.split(r"^## (\S+)[^\n]*$", new, flags=re.M)  # [before, heading, body, heading, body ...]
    for heading, body in zip(parts[1::2], parts[2::2]):
        lines = [l for l in body.splitlines() if l.strip()]
        if heading not in added:
            continue
        if not lines:
            empty.append(heading)
        for line in lines:
            if not line.startswith("- "):
                other.append({"text": line[:60], "section": heading})
                continue
            m = PREFIX.match(line)
            body_text = line[m.end():] if m else line[2:]
            entries.append({"text": line[:60], "section": heading, "prefix": m.group(1) if m else None,
                            "sentences": [{"words": len(s.split()), "start": " ".join(s.split()[:6])} for s in sentences(body_text)]})
    return {"edited": "CHANGELOG.md" in changed, "top_version": top, "new_headings": added, "entries": entries, "other": other,
            "empty_sections": empty}


# Facts --------------------------------------------------------------------------------------------------------------------

def active_changes(root):
    """Change folders other than archive/ that the commit holds (in the index) or that hold a file on disk."""
    found = set()
    for path in paths(root, "ls-files", "--", "openspec/changes/"):
        parts = path.split("/")
        if len(parts) > 3 and parts[2] != "archive":
            found.add(parts[2])
    d = os.path.join(root, "openspec", "changes")
    for n in (os.listdir(d) if os.path.isdir(d) else []):
        if n != "archive" and any(files for _, _, files in os.walk(os.path.join(d, n))):
            found.add(n)
    return sorted(found)


ARCHIVED_DESIGN = re.compile(r"^openspec/changes/archive/[^/]+/design\.md$")
UNOPENED = re.compile(r"\b(issue to open|open an issue|open a new issue)\b", re.I)


def deferrals(root, added_or_modified):
    """The deferrals without an issue in each archived design.md the change adds or modifies (#432): a top-level bullet in a
    Non-Goals section (a heading that holds "Non-Goals", such as "## Goals / Non-Goals", down to the next heading of its level
    or above) with no #<number> on its lines (kind "no issue"; "- None." is no deferral), and any line that says an issue is
    still to open (kind "unopened"). Lines in a code fence are skipped."""
    found = []
    for path in added_or_modified:
        if not ARCHIVED_DESIGN.match(path):
            continue
        level, fence, bullet = None, False, None  # level: of the Non-Goals heading; bullet: [line, text, number seen]

        def close():
            if bullet and not bullet[2]:
                found.append({"file": path, "line": bullet[0], "kind": "no issue", "text": bullet[1]})

        for n, line in enumerate((show(root, "", path) or "").splitlines(), 1):
            if line.lstrip().startswith(("```", "~~~")):
                fence = not fence
                continue
            if fence:
                continue
            if UNOPENED.search(line):
                found.append({"file": path, "line": n, "kind": "unopened", "text": line.strip()})
            m = re.match(r"(#{1,6})\s+(.*)", line)
            if m:
                close()
                bullet = None
                if re.search(r"non-?\s?goals", m.group(2), re.I):
                    level = len(m.group(1))
                elif level and len(m.group(1)) <= level:
                    level = None
            elif level and re.match(r"[-*]\s", line):
                close()
                bullet = None if re.match(r"[-*]\s+none\.?\s*$", line, re.I) else [n, line.strip(), bool(re.search(r"#\d+", line))]
            elif bullet and line[:1] in (" ", "\t") and line.strip():
                bullet[2] = bullet[2] or bool(re.search(r"#\d+", line))
            elif bullet and line.strip():
                close()
                bullet = None
        close()
    return sorted(found, key=lambda d: (d["file"], d["line"]))


def last_tag(root, base):
    """The newest release tag (v and a digit, as in v1.3.0) reachable from base (git describe), or None when there is none."""
    p = subprocess.run(["git", "-C", root, "describe", "--tags", "--abbrev=0", "--match", "v[0-9]*", base], stdout=subprocess.PIPE,
                       stderr=subprocess.PIPE, text=True, timeout=remaining())
    return p.stdout.strip() or None if p.returncode == 0 else None


def addon_since_tag(root, tag):
    """The paths under CheckThat/ other than the TOC files that differ between tag and the index; [] when there is no tag. Code that
    landed after the last release while its version bump waited."""
    if not tag:
        return []
    names = paths(root, "diff", "--cached", "--no-renames", "--name-only", tag, "--", "CheckThat/")
    return sorted(set(names) - set(TOCS))


def contract_doc(text):
    rows = re.findall(r"^doc: *(.*)$", text or "", re.M)
    return int(rows[0]) if len(rows) == 1 and re.fullmatch(r"[1-9][0-9]*", rows[0]) else None


def facts(root):
    base = base_of(root)
    changed = sorted(set(paths(root, "diff", "--cached", "--no-renames", "--name-only", base)))
    status = paths(root, "diff", "--cached", "--no-renames", "--name-status", base)  # status, path, status, path, ...
    added_or_modified = sorted({p for s, p in zip(status[::2], status[1::2]) if s[:1] in ("A", "M")})
    tocs = {t: toc_version(show(root, "", t)) for t in TOCS}
    before, after = toc_version(show(root, base, TOCS[0])), tocs[TOCS[0]]
    vb, va = vtuple(before), vtuple(after)
    contract_path = "docs/agent-integration.md"
    contract = show(root, "", contract_path) or ""
    m = re.search(r"^checkthat:\s*(\S+)", contract, re.M)
    tag = last_tag(root, base)
    return {
        "last_tag": tag,
        "tag_version": toc_version(show(root, tag, TOCS[0])) if tag else None,
        "addon_since_tag": addon_since_tag(root, tag),
        "base": base,
        "changed": changed,
        "added_or_modified": added_or_modified,
        "active_changes": active_changes(root),
        "toc": tocs,
        "version": {"base": before, "head": after, "changed": any(v != before for v in tocs.values()),
                    "raised": bool(vb and va and va > vb), "major_raised": bool(vb and va and va[0] > vb[0])},
        "contract_version": m.group(1) if m else None,
        "contract_doc": {"base": contract_doc(show(root, base, contract_path)), "head": contract_doc(contract)},
        "changelog": changelog_facts(root, base, changed),
        "schemas": schema_facts(root, base),
        "deferrals": deferrals(root, added_or_modified),
    }


def write_json(path, data):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w") as fh:
        json.dump(data, fh, indent=2, sort_keys=True)
        fh.write("\n")


def check(root, *, defer_full_run=False):
    """(exit code, deny text, warn text). Runs conftest on fresh facts; exit 2 when the gate cannot run."""
    try:
        path = os.path.join(root, FACTS)
        data = facts(root)
        if defer_full_run:
            data["defer_full_run"] = True
        write_json(path, data)
    except subprocess.TimeoutExpired:
        raise
    except Exception as e:  # any failure blocks
        return 2, "gate facts failed: %s: %s" % (type(e).__name__, e), ""
    exe = shutil.which("conftest")
    if not exe:
        return 2, INSTALL, ""
    p = subprocess.run([exe, "test", "--no-color", "--all-namespaces", "--policy", os.path.join(root, "policy"), path],
                       cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=remaining())
    lines = p.stdout.splitlines()
    deny = "\n".join(l for l in lines if l.startswith("FAIL"))
    warn = "\n".join(l for l in lines if l.startswith("WARN"))
    if p.returncode not in (0, 1) or (p.returncode == 1 and not deny):
        return 2, "conftest failed:\n" + p.stdout, warn
    return p.returncode, deny, warn


def github_read(path):
    result = subprocess.run(["gh", "api", "--hostname", "github.com",
                             "repos/NullStatBonus/wow-checkthat/" + path],
                            capture_output=True, check=True, timeout=6)
    return json.loads(result.stdout)


def protected_main(base):
    """Require one enforced, non-bypassable ruleset covering both rules on current main."""
    try:
        if github_read("branches/main")["commit"]["sha"] != base:
            return False
        applied = github_read("rules/branches/main")
        ids = {r["ruleset_id"] for r in applied if r["type"] == "pull_request"}
        ids &= {r["ruleset_id"] for r in applied if r["type"] == "required_status_checks"}
        if len(ids) != 1:
            return False
        ruleset = github_read("rulesets/%d" % ids.pop())
        if ruleset["enforcement"] != "active" or ruleset["bypass_actors"] != []:
            return False
        rules = {r["type"]: r for r in ruleset["rules"]}
        checks = rules["required_status_checks"]["parameters"]
        return ("pull_request" in rules and checks["strict_required_status_checks_policy"] is True
                and any(c.get("context") == "test" and c.get("integration_id") == 15368
                        for c in checks["required_status_checks"]))
    except (OSError, subprocess.SubprocessError, ValueError, LookupError, TypeError, AttributeError):
        return False


def feature_push(root, update, remote, url, base):
    ref, sha, target, _ = update
    if (remote != "origin" or ref != target
            or not re.fullmatch(r"refs/heads/(feature|fix|docs|perf|test|chore)/.+", ref)
            or url not in ("https://github.com/NullStatBonus/wow-checkthat.git",
                           "git@github.com:NullStatBonus/wow-checkthat.git")):
        return False
    try:
        if (git(root, "remote", "get-url", "--push", "--all", "origin").splitlines() != [url]
                or git(root, "symbolic-ref", "HEAD").strip() != ref
                or git(root, "rev-parse", "HEAD").strip() != sha
                or git(root, "rev-parse", "refs/remotes/origin/main").strip() != base):
            return False
        # An older checkout may have a Linux-only status with the same name.
        workflow = show(root, base, ".github/workflows/ci.yml") or ""
        if "needs.windows.result" not in workflow:
            return False
        subprocess.run(["make", "-q", "build"], cwd=root, capture_output=True, check=True, timeout=6)
    except (GateError, OSError, subprocess.SubprocessError):
        return False
    return protected_main(base)


def pre_push(root, lines, remote=None, url=None):
    """The git pre-push hook (.githooks, make hooks): for each ref the push sends (stdin lines "<local ref> <local sha> <remote
    ref> <remote sha>"), the rules on that commit and a stamp unless a single protected feature push qualifies. A deleted
    ref sends nothing and is skipped. 0 passes, 1 blocks, 2 when the gate cannot run."""
    rc, out = 0, []
    saved = {k: os.environ.get(k) for k in ("GIT_INDEX_FILE", "GATE_BASE")}
    tmp = tempfile.mkdtemp()
    try:
        lines = list(lines)
        for line in lines:
            parts = line.split()
            if len(parts) != 4 or not all(re.fullmatch(r"[0-9a-f]{40}", s) for s in (parts[1], parts[3])):
                print("Change gate: invalid git pre-push update", file=sys.stderr)
                return 2
            if parts[1] == "0" * 40:
                if parts[0] != "(delete)":
                    return 2
                continue
            ref, sha = parts[0], parts[1]
            tree = git(root, "rev-parse", sha + "^{tree}").strip()
            os.environ["GATE_BASE"] = saved["GATE_BASE"] or git(root, "merge-base", sha, "origin/main").strip()
            os.environ["GIT_INDEX_FILE"] = fresh_index(root, tmp, tree)["GIT_INDEX_FILE"]
            problem = stamp_problem(root, tree)
            defer = bool(problem and len(lines) == 1 and not saved["GATE_BASE"]
                         and feature_push(root, parts, remote, url, os.environ["GATE_BASE"]))
            r, deny, warn = check(root, defer_full_run=defer)
            if defer and not r:
                problem = None
                out.append("Change gate: run make verify-release locally on the finished commit before merging the protected PR.")
            blocked = [t for t in (deny if r else "", problem and "STAMP: " + problem) if t]
            out += ([warn] if warn else []) + (["Change gate blocked the push of %s:" % ref] + blocked if blocked else [])
            rc = max(rc, r, 1 if problem else 0)
    finally:
        for k, v in saved.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        shutil.rmtree(tmp, ignore_errors=True)
    for text in out:
        print(text, file=sys.stderr)
    return rc


# Stamp --------------------------------------------------------------------------------------------------------------------

def run_git(root, args, env, data=None, cwd=None):
    p = subprocess.run(["git"] + ([] if cwd else ["-C", root]) + args, env=env, input=data, cwd=cwd,
                       stdin=None if data is not None else subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                       timeout=remaining())
    if p.returncode:
        raise GateError("git %s failed: %s" % (" ".join(args), p.stderr.decode(errors="replace").strip()))
    return p.stdout.decode(errors="replace").strip()


SKIP_WORKTREE, INTENT_TO_ADD = 0x40000000, 0x20000000  # index entry flags that git ls-files --debug prints


def index_flags(root):
    """([skip-worktree paths], [intent-to-add paths]) of the index. git ls-files --debug -z prints each path, a NUL, then lines
    of stat data that end with flags in hex."""
    out = subprocess.run(["git", "-C", root, "ls-files", "--debug", "-z"], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                         timeout=remaining())
    if out.returncode:
        raise GateError("git ls-files failed: %s" % out.stderr.decode(errors="replace").strip())
    skip, ita = [], []
    for m in re.finditer(rb"(.*?)\0 [^\0]*?\tflags: ([0-9a-f]+)\n", out.stdout, re.S):
        path, flags = m.group(1).decode("utf-8", "surrogateescape"), int(m.group(2), 16)
        if flags & SKIP_WORKTREE:
            skip.append(path)
        if flags & INTENT_TO_ADD:
            ita.append(path)
    return skip, ita


def temp_index(root, tmp):
    """An environment whose GIT_INDEX_FILE is a new index in tmp holding the entries of the current one without their stat data,
    so git add hashes every file and never trusts a file time (a copied index can make a same-second, same-size edit look unchanged)."""
    env = dict(os.environ, GIT_INDEX_FILE=os.path.join(tmp, "index"))
    entries = subprocess.run(["git", "-C", root, "ls-files", "-s", "-z"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=remaining())
    if entries.returncode:
        raise GateError("git ls-files failed: %s" % entries.stderr.decode(errors="replace").strip())
    run_git(root, ["update-index", "-z", "--index-info"], env, entries.stdout)
    # ls-files -s leaves out two flags (#456). Skip-worktree: a sparse checkout's absent files and update-index --skip-worktree
    # files are not deletions or edits. Intent-to-add (git add -N): no blob yet, so write-tree leaves the file out, as the real
    # index does, and git add -A takes its content; once its file is gone it is out of both, as git add -A drops it.
    skip, ita = index_flags(root)
    if skip:
        run_git(root, ["update-index", "--skip-worktree", "-z", "--stdin"], env, "\0".join(skip).encode())
    if ita:
        run_git(root, ["update-index", "--force-remove", "-z", "--stdin"], env, "\0".join(ita).encode())
        there = [p for p in ita if os.path.lexists(os.path.join(root, p))]
        if there:  # literal paths: a name such as a*.lua is not a glob
            run_git(root, ["add", "--sparse", "-N", "--pathspec-from-file=-", "--pathspec-file-nul"],
                    dict(env, GIT_LITERAL_PATHSPECS="1"), "\0".join(there).encode())
    return env


def worktree_tree(root, add="-A"):
    """The tree of the working copy (tracked and untracked files that are not ignored; with add="-u" tracked files only)."""
    tmp = tempfile.mkdtemp()
    try:
        env = temp_index(root, tmp)
        run_git(root, ["add", add], env)
        return run_git(root, ["write-tree"], env)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def stamp(root, test_rc, check_rc, before=None):
    """Write build/verify.json when both runs passed and the tree is still the one they started on (before), else remove it."""
    path = os.path.join(root, STAMP)
    if os.path.exists(path):
        os.remove(path)
    if test_rc or check_rc:
        print("make verify failed (make test exit %d, make check exit %d): no stamp" % (test_rc, check_rc), file=sys.stderr)
        return 1
    tree = worktree_tree(root)
    if before is not None and tree != before:
        print("files changed while make verify ran, so the tests did not see this tree: no stamp. Run make verify again.", file=sys.stderr)
        return 1
    data = {"tree": tree, "head": git(root, "rev-parse", "HEAD").strip(),
            "time": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "test": test_rc, "check": check_rc}
    write_json(path, data)
    print("verified: wrote %s for tree %s" % (STAMP, data["tree"]))
    return 0


def stamp_problem(root, want=None):
    """None when build/verify.json records the tree want (default: the tree of HEAD; a list: any of them), else the reason."""
    try:
        with open(os.path.join(root, STAMP)) as fh:
            data = json.load(fh)
    except (OSError, ValueError):
        return "no verification stamp: run make verify, then retry"
    tree = data.get("tree") if isinstance(data, dict) else None
    if tree not in ([want] if isinstance(want, str) else want or [git(root, "rev-parse", "HEAD^{tree}").strip()]):
        return "the verification stamp is for another tree (files changed since make verify): run make verify, then retry"
    return None


# Hook ---------------------------------------------------------------------------------------------------------------------

# The delimiter of a heredoc: quoted, or any unquoted word up to white space or a shell metacharacter (<<END-MSG)
HEREDOC = re.compile(r"<<(?!<)(-?)[ \t]*(?:'([^']*)'|\"([^\"]*)\"|\\?([^\s;&|()<>'\"\x60\\]+))")


def skip_heredocs(command, i, pending):
    """(the index of the end of the last heredoc body that starts after the newline at i, [the text of each body]);
    pending: [(tabs, word)]."""
    bodies = []
    for tabs, word in pending:
        lines = []
        while i + 1 < len(command):
            end = command.find("\n", i + 1)
            end = len(command) if end < 0 else end
            line = command[i + 1:end]
            i = end
            if (line.lstrip("\t") if tabs else line) == word:
                break
            lines.append(line.lstrip("\t") if tabs else line)
        bodies.append("\n".join(lines))
    return i, bodies


def arithmetic_end(command, i):
    """The index after the `))` that closes the `((` at i, or 0 when the parentheses do not close with `))` (then `((` opens
    two subshells)."""
    depth = 2
    for j in range(i + 2, len(command)):
        if command[j] == "(":
            depth += 1
        elif command[j] == ")":
            depth -= 1
            if depth == 0:
                return j + 1 if command[j - 1] == ")" else 0
    return 0


def substitution_end(command, i):
    """The index after the `)` that closes the `$(` at i (the end of the text when it does not close). Quoted text and
    heredoc bodies inside it are skipped, so a quote or a `)` in a message (`-m "$(cat <<'EOF' ... EOF)"`) does not end it."""
    depth, j, quote, pending = 1, i + 2, None, []
    while j < len(command):
        c = command[j]
        if c == "\n" and pending:
            j, _ = skip_heredocs(command, j, pending); pending = []
        elif quote:
            if c == "\\" and quote == '"':
                j += 1
            elif c == quote:
                quote = None
        elif c == "\\":
            j += 1
        elif c in "'\"":
            quote = c
        elif command.startswith("<<", j) and not command.startswith("<<<", j) and (m := HEREDOC.match(command, j)):
            pending.append((bool(m.group(1)), next(g for g in m.groups()[1:] if g is not None))); j = m.end() - 1
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
            if depth == 0:
                return j + 1
        j += 1
    return len(command)


def in_quotes_substitution(text, i, quote):
    """True when a `$(` (not arithmetic) starts at i inside double quotes: the shell reads it as commands there too."""
    return quote == '"' and text.startswith("$(", i) and not text.startswith("$((", i)


def segments(command):
    """[(simple command, the operator that ends it)] of a shell line: split on ; & | && || ( ) backticks and newlines outside quotes,
    with comments and line continuations left out. A heredoc body is not part of a command: it follows the command of its
    line as (body, "<<"). Arithmetic, `$(( ))` and `(( ))`, stays in its command."""
    out, cur, quote, i, pending, pending_q = [], [], None, 0, [], []
    while i < len(command):
        c = command[i]
        if in_quotes_substitution(command, i, quote):
            end = substitution_end(command, i)  # one piece of the quoted text, whatever quotes it holds
            cur.append(command[i:end]); i = end - 1
        elif quote:
            cur.append(c)
            if c == "\\" and quote == '"' and i + 1 < len(command):
                cur.append(command[i + 1]); i += 1
            elif c == quote:
                quote = None
        elif c in "'\"":
            quote = c; cur.append(c)
        elif c == "\\" and command[i + 1:i + 2] == "\n":
            i += 1  # a line continuation: the backslash and the newline are not there
        elif c == "\\" and i + 1 < len(command):
            cur.append(c); cur.append(command[i + 1]); i += 1
        elif c == "#" and (not cur or cur[-1] in " \t"):  # a comment runs to the end of the line
            end = command.find("\n", i)
            i = (len(command) if end < 0 else end) - 1
        elif c == "&" and (cur[-1:] in (["<"], [">"]) or command[i + 1:i + 2] == ">"):
            cur.append(c)  # part of a redirection (2>&1, &>f), not a separator
        elif command.startswith("((", i) and arithmetic_end(command, i):
            end = arithmetic_end(command, i)  # (( 1<<x )) and $(( 1<<x )) are arithmetic: no subshell, no heredoc
            cur.append(command[i:end]); i = end - 1
        elif c in ";&|()\x60\n":
            term = c
            if c in "&|" and command[i + 1:i + 2] == c:
                term = c * 2; i += 1
            out.append(("".join(cur), term)); cur = []
            if c == "\n" and pending:
                i, bodies = skip_heredocs(command, i, pending); pending = []
                out += [(body, "<<" if q else "<<u") for body, q in zip(bodies, pending_q)]; pending_q = []
        elif command.startswith("<<<", i):  # a here-string has no body
            cur.append("<<<"); i += 2
        elif command.startswith("<<", i) and (m := HEREDOC.match(command, i)):
            quoted = m.group(2) is not None or m.group(3) is not None or "\\" in m.group(0)
            pending.append((bool(m.group(1)), next(g for g in m.groups()[1:] if g is not None))); pending_q.append(quoted); cur.append(m.group(0)); i = m.end() - 1
        else:
            cur.append(c)
        i += 1
    out.append(("".join(cur), ""))
    return out


GIT_VALUE_OPTS = ("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path", "--config-env")
# Options whose value is the next word (short letters end a flag group; the value may also be attached)
SHORT_VALUE = {"commit": "mFCct", "tag": "mFu"}
SHORT_ATTACHED = {"commit": "uS"}  # optional value, only ever attached (-uall, -Skey)
LONG_VALUE = {
    "commit": {"--message", "--file", "--reuse-message", "--reedit-message", "--template", "--author", "--date", "--cleanup",
               "--fixup", "--squash", "--trailer", "--pathspec-from-file"},
    "tag": {"--message", "--file", "--local-user", "--cleanup", "--sort", "--format", "--contains", "--no-contains",
            "--merged", "--no-merged", "--points-at"},
}
# git tag with one of these lists, deletes or checks tags; it creates none
TAG_NO_CREATE = {"-l", "--list", "-d", "--delete", "-v", "--verify", "--contains", "--no-contains", "--merged",
                 "--no-merged", "--points-at", "-n"}


def split_args(sub, rest):
    """(flags, args) of a git subcommand: its options, with the values of value-taking options dropped, and its plain arguments."""
    flags, args, j = [], [], 0
    while j < len(rest):
        w = rest[j]; j += 1
        if w == "--":
            args += rest[j:]
            break
        if w.startswith("--"):
            flags.append(w.split("=", 1)[0])
            if "=" not in w and w in LONG_VALUE.get(sub, ()):
                j += 1
        elif w.startswith("-") and len(w) > 1:
            for k, ch in enumerate(w[1:]):
                flags.append("-" + ch)
                if ch in SHORT_VALUE.get(sub, ""):
                    j += k == len(w) - 2  # the value is the next word unless it is attached
                    break
                if ch in SHORT_ATTACHED.get(sub, ""):
                    break
        else:
            args.append(w)
    return flags, args


SHELL_WORDS = {"if", "then", "else", "elif", "do", "while", "until", "!", "{", "}"}
# commands that run the rest of their line, with the short options that take a value
WRAPPERS = {"sudo": "ugphCrtTUD", "env": "uCS", "time": "", "nice": "n", "nohup": "", "command": "", "exec": "a", "xargs": "InPdELsal"}
SHELLS = {"bash", "sh", "zsh", "dash"}


def split_words(seg):
    """[(word, quoted)] for a simple command, read the way a POSIX shell reads quotes and backslashes. quoted is true when the
    word's first character came from a quote or a backslash (so `"<a> b"` is an argument and `<f` is a redirection). An open
    quote runs to the end."""
    out, cur, quote, lead, started, i = [], [], None, False, False, 0
    while i < len(seg):
        c = seg[i]
        if in_quotes_substitution(seg, i, quote):
            end = substitution_end(seg, i)
            cur.append(seg[i:end]); i = end - 1
        elif quote:
            if c == quote:
                quote = None
            elif c == "\\" and quote == '"' and i + 1 < len(seg) and seg[i + 1] in '"\\':
                i += 1; cur.append(seg[i])
            else:
                cur.append(c)
        elif c.isspace():
            if started:
                out.append(("".join(cur), lead)); cur, started = [], False
        else:
            if not started:
                started, lead = True, c in "'\"\\"
            if c in "'\"":
                quote = c
            elif c == "\\" and i + 1 < len(seg):
                i += 1; cur.append(seg[i])
            else:
                cur.append(c)
        i += 1
    if started:
        out.append(("".join(cur), lead))
    return out


def without_redirects(words):
    """The words (see split_words) without redirections: `> f`, `2>f`, `&>f`, `&>> f` and a bare `2>` left by a split at `&`. A quoted word
    that begins with < or > is an argument."""
    out, skip = [], False
    for w, quoted in words:
        if skip:
            skip = False
        elif quoted:
            out.append(w)
        elif re.fullmatch(r"(?:\d*|&)[<>]+", w):
            skip = True
        elif not re.match(r"(?:\d*|&)[<>]", w):
            out.append(w)
    return out


def command_words(words):
    """The words of a simple command without leading assignments, shell keywords and wrappers (sudo, env -i, time -p, xargs ...)."""
    while words:
        name = os.path.basename(words[0])
        if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*=.*", words[0]) or words[0] in SHELL_WORDS:
            words = words[1:]
        elif name in WRAPPERS:
            words = words[1:]
            while words and words[0].startswith("-") and len(words[0]) > 1:
                opt, words = words[0], words[1:]
                if opt == "--":
                    break
                if len(opt) == 2 and opt[1] in WRAPPERS[name]:
                    words = words[1:]
        else:
            break
    return words


def move(cwd, base, words):
    """The folder after `cd words[0]` (or `pushd`, `git -C`) from cwd; base when the word needs the shell to read (a variable, a
    glob, `-`, `+1`)."""
    d = words[0]
    if re.search(r"[$\x60*?\[]", d) or d[:1] in ("-", "+"):
        return base
    return os.path.normpath(os.path.join(cwd, os.path.expanduser(d)))


def substitutions(seg):
    """The command lines inside `$( )` and backticks in the double-quoted parts of a simple command (unquoted ones are
    commands of their own already, and single quotes run nothing)."""
    out, quote, i = [], None, 0
    while i < len(seg):
        c = seg[i]
        if quote == "'":
            quote = None if c == "'" else quote
        elif c == "\\":
            i += 1
        elif c == '"':
            quote = None if quote else c
        elif c == "'" and not quote:
            quote = c
        elif in_quotes_substitution(seg, i, quote):
            end = substitution_end(seg, i)
            out.append(seg[i + 2:end - 1] if seg[end - 1] == ")" else seg[i + 2:end]); i = end - 1
        elif quote and c == "\x60":
            j = seg.find("\x60", i + 1)
            j = len(seg) if j < 0 else j
            out.append(seg[i + 1:j]); i = j
        i += 1
    return out


QUOTED = re.compile(r""""(?:[^"\\]|\\.)*"|'[^']*'""", re.S)
RUNS_STRING = re.compile(r"\beval\b|(?:^|\s)-c\s")
# commands that print text or count/slice bytes with -c and never execute arguments (#458)
NO_EXEC_CMDS = {"echo", "printf"}
NO_RUN_C = {"grep", "egrep", "fgrep", "rg", "wc", "head", "tail"}
# git as a command word (not .git/ or part of a path or a name), then commit, push or tag as a word of their own
GIT_WORD = re.compile(r"""(?:^|[\s"'\x60(=])(?:[\w./~-]*/)?git\s(.*)""", re.S)
GATED_WORD = re.compile(r"(?<![\w./-])(?:commit|push|tag)(?![\w.-])")
GH_WORD = re.compile(r"""(?:^|[\s"'\x60(=/])gh\s.*\brelease\b.*\bcreate\b""", re.S)


def names_git(seg, cmd_name=None):
    """What the text of a simple command the parser did not read as git stands for: "guess" when it names git as a command
    word with commit, push or tag after it (or gh ... release create), "add" when it names git without them (it may stage
    anything, which counts when a commit follows), else None. Quoted text counts only when the command can run a string
    (eval, -c, excluding grep/wc/head/tail -c); echo and printf run nothing."""
    if cmd_name in NO_EXEC_CMDS:
        return None
    bare = QUOTED.sub(" ", seg)
    runs_str = RUNS_STRING.search(bare) and cmd_name not in NO_RUN_C
    text = seg if runs_str else bare
    m = GIT_WORD.search(text)
    if m and GATED_WORD.search(m.group(1)) or GH_WORD.search(text):
        return "guess"
    return "add" if m else None


# git subcommands that stage by other means than git add: the hook cannot replay them, so the working copy stands for them
STAGERS = {"mv", "rm", "apply", "update-index", "read-tree", "restore", "reset", "merge", "cherry-pick", "revert"}


def stages(sub, flags, args, rest):
    """True when a git subcommand may change the index by itself: one of STAGERS, git stash pop or apply, and git checkout
    with paths (`checkout REF -- PATH`, `checkout REF PATH`); a checkout that only changes branch keeps the index."""
    if sub == "stash":
        return args[:1] in (["pop"], ["apply"])
    if sub == "checkout":
        return not {"-b", "-B", "--orphan"} & set(flags) and ("--" in rest or len(args) > 1)
    return sub in STAGERS


# git subcommands known not to move HEAD (an allow list: any other subcommand may move it, and so may git behind a command the
# parser does not read). A git tag that creates a tag is judged as a tag already.
SAFE_GIT = {"status", "log", "show", "diff", "add", "stage", "commit", "push", "fetch", "stash", "config", "remote", "rev-parse",
            "ls-files", "ls-tree", "grep", "blame", "describe", "shortlog", "branch", "tag", "notes", "worktree", "help", "version",
            "restore", "mv", "rm", "apply"}
# with one of these words a git command only stops, shows or tries what it would do
NO_MOVE_WORDS = {"--abort", "--quit", "--dry-run", "--help", "-h"}
# gh commands that move HEAD of the local checkout
GH_MOVES = (("pr", "merge"), ("pr", "checkout"), ("repo", "sync"))
# git as a command word with its subcommand, anywhere in a text the parser did not read
GIT_SUB = re.compile(r"""(?:^|[\s"'\x60(=;&|])(?:[\w./~-]*/)?git\s+([\w-]+)""")


def moves_head(sub, rest):
    """True unless the git subcommand is known not to move HEAD (SAFE_GIT) or its words include --abort, --quit, --dry-run,
    --help or -h. pull, merge, rebase, cherry-pick, revert, am, reset, checkout, switch and any unknown subcommand move it, a
    merge --squash or a cherry-pick -n too."""
    return sub not in SAFE_GIT and not NO_MOVE_WORDS & set(rest)


def gh_moves(words):
    """"gh pr merge", "gh pr checkout" or "gh repo sync" when the gh command is one of them, else None."""
    for a, b in GH_MOVES:
        if a in words and b in words[words.index(a) + 1:]:
            return "gh %s %s" % (a, b)
    return None


# options of git add or git commit that take what to stage from a file or from answers at the prompt
ASKS = {"add": {"--pathspec-from-file", "-p", "--patch", "-i", "--interactive", "-e", "--edit"},
        "stage": {"--pathspec-from-file", "-p", "--patch", "-i", "--interactive", "-e", "--edit"},
        "commit": {"--pathspec-from-file", "-p", "--patch", "--interactive"}}


GIT_BUILTINS = {
    "add", "am", "apply", "archive", "bisect", "blame", "branch", "bundle", "checkout", "cherry-pick", "clean",
    "clone", "commit", "config", "describe", "diff", "fetch", "format-patch", "gc", "grep", "init", "log",
    "ls-files", "ls-remote", "ls-tree", "merge", "mv", "notes", "pull", "push", "read-tree", "rebase", "reflog", "remote",
    "repack", "reset", "restore", "rev-list", "rev-parse", "revert", "rm", "shortlog", "show", "sparse-checkout",
    "stage", "stash", "status", "submodule", "switch", "tag", "update-index", "worktree",
}


def _heredoc_substitutions(seg):
    """Extract $(...) and backtick command bodies from an unquoted heredoc, skipping backslash-escaped ones."""
    out, i, n = [], 0, len(seg)
    while i < n:
        c = seg[i]
        if c == "\\" and i + 1 < n:
            i += 2
            continue
        if seg.startswith("$(", i) and not seg.startswith("$((", i):
            end = substitution_end(seg, i)
            out.append(seg[i + 2:end - 1] if end > 0 and seg[end - 1] == ")" else seg[i + 2:end])
            i = end
            continue
        if c == "\x60":
            j = i + 1
            while j < n and seg[j] != "\x60":
                j += 2 if seg[j] == "\\" else 1
            out.append(seg[i + 1:j])
            i = j + 1
            continue
        i += 1
    return out


def git_aliases(cwd):
    """Read git alias.* definitions for cwd (cached per repo by caller); returns {alias_name: expansion}, or None on error (fail-closed)."""
    try:
        r = subprocess.run(["git", "config", "--get-regexp", r"^alias\."], cwd=cwd, capture_output=True, text=True, timeout=2)
    except (OSError, subprocess.SubprocessError):
        return None
    # git config --get-regexp exits 1 when no aliases are configured (that is normal, empty dict).
    if r.returncode not in (0, 1):
        return None
    out = {}
    for line in r.stdout.splitlines():
        k, _, v = line.partition(" ")
        if k.startswith("alias.") and v:
            out[k[6:]] = v.strip()
    return out


def git_steps(command, cwd=None, isdir=os.path.isdir, aliases=None, _depth=0, _alias_cache=None):
    """The git steps of a shell line that the gate cares about, in order, as (kind, data, folder): ("add", [args]) (None for
    args: staging the hook cannot replay, such as git mv, xargs git add, --pathspec-from-file or -p),
    ("commit", {"all": bool, "paths": [...], "include": bool}), ("push", None), ("tag", None) for a tag it creates (git tag,
    gh release create) and ("guess", None) for a simple command the parser did not read as git whose text names git with
    commit, push or tag (`timeout 60 git push`, `eval "git push"`); one that names git without them is ("add", None). A step
    that may move HEAD adds ("moves", what) after any step it stands for: a git subcommand that moves_head does not clear,
    gh pr merge, gh pr checkout or gh repo sync, and git behind a command the parser does not read (before a guess whose
    text names a moving git command ahead of its last git command, as in `eval 'git pull && git push'`).
    The folder is where the step runs: cwd, moved by each earlier `cd`, `pushd` and `popd` and by the step's `git -C`. A `cd`
    takes effect before `&&` and before `|| exit` or `|| return` (the line stops when it fails), never before `|` or `&`, and
    else when its folder exists (isdir). A folder it cannot read without running the shell (a variable, `cd -`) counts as
    cwd, and a `cd` inside `( )`, backticks or `$( )` ends there. A heredoc or here-string that a shell reads (`bash <<EOF`,
    `cat <<EOF | sh`, `sh <<< "..."`) is read as commands, and so is `$( )` or backticks inside double quotes."""
    base = cwd = os.path.abspath(cwd or os.getcwd())
    if _alias_cache is None:
        _alias_cache = {}
    steps, stack, dirs, after, fed = [], [], [], "", False
    segs = segments(command)
    for n, (seg, term) in enumerate(segs):
        if term in ("<<", "<<u"):  # a heredoc body: commands when a shell on its line reads it; unquoted bodies still run $(...) and backticks (#458)
            if fed:
                steps += git_steps(seg, cwd, isdir, aliases, _depth, _alias_cache)
            elif term == "<<u":
                for body in _heredoc_substitutions(seg):
                    steps += git_steps(body, cwd, isdir, aliases, _depth, _alias_cache)
            continue
        if after == "(" or (after == "\x60" and not (stack and stack[-1][0] == "\x60")):
            stack.append((after, cwd, list(dirs)))  # a subshell or backtick opens: its cd/pushd does not outlive it (#458)
        elif after in (")", "\x60") and stack and stack[-1][0] == ("(" if after == ")" else "\x60"):
            _, cwd, dirs = stack.pop()
        elif after == "\n":
            fed = False
        after = term
        here = cwd
        raw = split_words(seg)
        plain = without_redirects(raw)
        words = command_words(plain)
        for body in substitutions(seg):
            steps += git_steps(body, cwd, isdir)
        if not words:
            continue
        name = os.path.basename(words[0])
        if name in SHELLS:  # bash -c 'git push', bash <<< 'git push': read the string as a shell line
            fed = True
            for j, w in enumerate(words[1:], 1):
                if w.startswith("-") and not w.startswith("--") and "c" in w and j + 1 < len(words):
                    steps += git_steps(words[j + 1], cwd, isdir)
                    break
            for j, (w, quoted) in enumerate(raw):
                if w.startswith("<<<") and not quoted:
                    steps += git_steps(w[3:] or (raw[j + 1][0] if j + 1 < len(raw) else ""), cwd, isdir)
            continue
        if words[0] in ("cd", "pushd"):
            moved = move(cwd, base, [w for w in words[1:] if w == "-" or not w.startswith("-")][:1] or ["~" if words[0] == "cd" else "-"])
            then = command_words(without_redirects(split_words(segs[n + 1][0])))[:1] if n + 1 < len(segs) else []
            stops = term == "&&" or (term == "||" and then in (["exit"], ["return"]))  # the line goes on only when cd worked
            if stops or (term not in ("|", "&") and isdir(moved)):
                if words[0] == "pushd":
                    dirs.append(cwd)
                cwd = moved
            continue
        if words[0] == "popd":
            cwd = dirs.pop() if dirs else base
            continue
        if name == "gh" and "release" in words and "create" in words[words.index("release"):]:  # creates a tag, wherever its options are
            steps.append(("tag", None, cwd))
            continue
        if name == "gh" and gh_moves(words):
            steps.append(("moves", gh_moves(words), cwd))
        if name != "git":
            kind = names_git(seg, name)
            if kind:  # git behind a command the parser does not read: it may move HEAD
                what = " ".join(plain)[:60]
                subs = GIT_SUB.findall(seg)
                early = kind == "guess" and any(moves_head(s, []) for s in subs[:-1])
                steps += [("moves", what, cwd)] if early else []
                steps.append((kind, None, cwd))
                steps += [] if early else [("moves", what, cwd)]
            continue
        i = 1
        inline_aliases = {}
        while i < len(words) and words[i].startswith("-"):
            if words[i] == "-C" and i + 1 < len(words):
                here = move(here, base, [words[i + 1]])
            elif words[i] == "-c" and i + 1 < len(words):
                ak, _, av = words[i + 1].partition("=")
                if ak.startswith("alias.") and av:
                    inline_aliases[ak[6:]] = av.strip()
            i += 2 if words[i] in GIT_VALUE_OPTS else 1
        if i >= len(words):
            continue
        sub, rest = words[i], words[i + 1:]
        if _depth < 3 and sub not in GIT_BUILTINS:
            exp = inline_aliases.get(sub)
            if exp is None:
                if aliases is not None:
                    cur_aliases = aliases.get(here, aliases) if isinstance(aliases, dict) and here in aliases and isinstance(aliases[here], dict) else aliases
                else:
                    if here not in _alias_cache:
                        _alias_cache[here] = git_aliases(here)
                    cur_aliases = _alias_cache[here]
                if cur_aliases is None:
                    steps.append(("guess", None, here))
                    continue
                exp = cur_aliases.get(sub) if isinstance(cur_aliases, dict) else None
            if exp:
                import shlex
                quoted_rest = " ".join(shlex.quote(a) for a in rest)
                tail = (" " + quoted_rest) if quoted_rest else ""
                if exp.startswith("!"):
                    steps += git_steps(exp[1:] + tail, here, isdir, aliases, _depth + 1, _alias_cache)
                else:
                    steps += git_steps("git " + exp + tail, here, isdir, aliases, _depth + 1, _alias_cache)
                continue
        flags, args = split_args(sub, rest)
        flag_set = set(flags)
        # --dry-run, -n (push), --help or -h only show or simulate what git would do (#458)
        dry_or_help = bool({"--dry-run", "--help", "-h"} & flag_set) or (sub == "push" and "-n" in flag_set)
        # what it stages is not on the line: it comes from xargs, from a file or from answers
        hidden = bool(ASKS.get(sub, set()) & flag_set) or any(os.path.basename(w) == "xargs" for w in plain[:len(plain) - len(words)])
        if dry_or_help:
            pass
        elif sub in ("add", "stage"):
            steps.append(("add", None if hidden else rest, here))
        elif stages(sub, flags, args, rest):
            steps.append(("add", None, here))
        elif sub == "commit":
            if hidden:
                steps.append(("add", None, here))
            steps.append(("commit", {"all": "-a" in flags or "--all" in flags, "paths": args,
                                     "include": "-i" in flags or "--include" in flags}, here))
        elif sub == "push":
            steps.append(("push", None, here))
        elif sub == "tag" and args and not TAG_NO_CREATE & flag_set:
            steps.append(("tag", None, here))
        if moves_head(sub, rest):
            steps.append(("moves", "git " + sub, here))
    return steps


def git_actions(command):
    """The gated git actions a shell line runs: a subset of {'commit', 'push', 'tag'}, plus 'all' for a commit -a."""
    found = set()
    for kind, data, _ in git_steps(command):
        if kind in ("commit", "push", "tag"):
            found.add(kind)
        if kind == "commit" and data["all"]:
            found.add("all")
    return found


def fresh_index(root, tmp, tree=None):
    """An environment whose GIT_INDEX_FILE is a new index in its own folder under tmp, filled from tree when there is one."""
    env = dict(os.environ, GIT_INDEX_FILE=os.path.join(tempfile.mkdtemp(dir=tmp), "index"))
    if tree:
        run_git(root, ["read-tree", tree], env)
    return env


def replay_add(root, args, env, cwd):
    """git add args on a temporary index, the way the line runs it. The whole working copy (git add -A) instead when the hook
    cannot replay it: args is None, git refuses the arguments as they are written (the shell would change `"$f"`, `{a,b}` or
    `~`; a path is missing), or the folder is not there yet."""
    if args is not None:
        try:
            return run_git(root, ["add"] + args, env, cwd=cwd)
        except (GateError, OSError):
            pass
    return run_git(root, ["add", "-A"], env)


def staged_for_steps(root, steps, tmp):
    """(environment of an index that holds the tree the last commit of the steps records, [the tree HEAD has at each push or tag])
    after the steps run, in order, on temporary indexes: each git add, each commit's -a or paths, and the whole working copy for a
    "guess" step or an add the hook cannot replay. A commit with paths and without -i records HEAD plus those paths only (the
    staged rest stays out); the others record the index. A commit moves HEAD to its tree, so a later push sends that tree. The
    real index is never touched."""
    stage = temp_index(root, tmp)
    head = git(root, "rev-parse", "HEAD^{tree}").strip()
    sends = []
    for kind, data, cwd in steps:
        if kind == "add":
            replay_add(root, data, stage, cwd)
        elif kind == "guess":
            run_git(root, ["add", "-A"], stage)
            head = run_git(root, ["write-tree"], stage)
        elif kind == "commit":
            if data["all"]:
                run_git(root, ["add", "-u"], stage)
            if data["paths"]:
                replay_add(root, ["--"] + data["paths"], stage, cwd)
            if data["paths"] and not data["include"]:
                only = fresh_index(root, tmp, head)
                replay_add(root, ["--"] + data["paths"], only, cwd)
                head = run_git(root, ["write-tree"], only)
            else:
                head = run_git(root, ["write-tree"], stage)
        elif kind in ("push", "tag"):
            sends.append(head)
    return fresh_index(root, tmp, head), sends


def gate_repo(root, steps):
    """(problems, warnings) for the gated steps that run in root: the commit rules on what the line stages (the final state when
    it commits more than once), and the stamp for a push or tag. A "guess" step stands for a line the hook could not read: a
    commit of the working copy and a push, whose stamp may be for HEAD, the index or the working copy."""
    guess = any(k == "guess" for k, _, _ in steps)
    actions = {k for k, _, _ in steps if k not in ("add", "guess", "moves")} | ({"commit", "push"} if guess else set())
    tmp = tempfile.mkdtemp()
    saved = os.environ.get("GIT_INDEX_FILE")
    wants, anyof = [], None  # trees the stamp must be for, each; trees it may be for, any
    try:
        if "commit" in actions:
            before = [git(root, "rev-parse", "HEAD^{tree}").strip(), run_git(root, ["write-tree"], dict(os.environ)), worktree_tree(root)] if guess else []
            stage, wants = staged_for_steps(root, steps, tmp)
            os.environ["GIT_INDEX_FILE"] = stage["GIT_INDEX_FILE"]  # the facts read what the commit will record
            if guess:
                anyof = before
        elif actions & {"push", "tag"}:
            wants = [git(root, "rev-parse", "HEAD^{tree}").strip()]
            os.environ["GIT_INDEX_FILE"] = fresh_index(root, tmp, wants[0])["GIT_INDEX_FILE"]  # a push sends HEAD, not what is staged
        rc, deny, warn = check(root)
    finally:
        if saved is None:
            os.environ.pop("GIT_INDEX_FILE", None)
        else:
            os.environ["GIT_INDEX_FILE"] = saved
        shutil.rmtree(tmp, ignore_errors=True)
    problems = [deny] if rc else []
    found = []
    for want in ([anyof] if anyof else []) + list(dict.fromkeys(wants)):
        p = stamp_problem(root, want)
        if p and p not in found:
            found.append(p)
    problems += ["STAMP: " + p for p in found]
    if problems:
        problems.insert(0, "Change gate blocked %s in %s:" % ("/".join(sorted(actions)), root))
    return problems, warn


def has_gates(root):
    return os.path.isfile(os.path.join(root, "tools", "gates.py")) and os.path.isdir(os.path.join(root, "policy"))


def step_root(folder):
    """The repository a step runs in: the one that holds folder, or its nearest folder that exists when folder is not there
    (the line makes it first, as in `mkdir -p X && cd X`, or git fails in it). None outside any repository: git fails there,
    and there is nothing to gate. Any other git failure is an error."""
    while not os.path.isdir(folder):
        folder, last = os.path.dirname(folder), folder
        if folder == last:
            return None
    try:
        return toplevel(folder)
    except GateError as e:
        if "not a git repository" in str(e):
            return None
        raise


def gate(event):
    command = (event.get("tool_input") or {}).get("command")
    cwd = os.path.abspath(event.get("cwd") or os.getcwd())
    command = command if isinstance(command, str) else str(command or "")
    repos = {}  # repository root -> its steps: each is judged with its own index and stamp
    for step in git_steps(command, cwd):
        root = step_root(step[2])
        if root and has_gates(root):
            repos.setdefault(root, []).append(step)
    problems, warns, asks = [], [], []
    only = os.environ.get("GATES_ONLY")  # a copy that handed this repository to us: judge it alone, and hand nothing on
    for root, steps in repos.items():
        if only and os.path.normcase(os.path.abspath(only)) != os.path.normcase(os.path.abspath(root)):
            continue
        if any(k not in ("add", "moves") for k, _, _ in steps):
            other = None if only else own_gate(root)
            if other:  # a repository with its own, different gates (a worktree on another branch) is judged by that copy
                p, w, a = judged_by(other, event, root)
                problems += p
                warns += w
                asks += a
                continue
            p, w = gate_repo(root, steps)
            problems += ["\n".join(p)] if p else []
            warns += w.splitlines()
            if not p:
                asks += moved_before_send(steps)
    # an older copy that judges every repository of the line repeats what another copy said: say each thing once
    problems, warns, asks = (list(dict.fromkeys(x)) for x in (problems, warns, asks))
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 2
    out = {"systemMessage": "Change gate warnings:\n" + "\n".join(warns)} if warns else {}
    if asks:
        reason = " ".join(asks)
        if event.get("permission_mode") in ASK_MODES and not event.get("agent_id"):
            out["hookSpecificOutput"] = {"hookEventName": "PreToolUse", "permissionDecision": "ask", "permissionDecisionReason": reason}
        else:  # nobody to answer, or an answer that could be given silently: block
            print(reason, file=sys.stderr)
            return 2
    if out:
        print(json.dumps(out))
    return 0


# permission modes in which Claude Code shows an ask to a person; in the others (bypassPermissions, dontAsk, headless runs) a hook
# ask could be approved or denied without one, so the hook blocks instead
ASK_MODES = ("default", "acceptEdits", "plan", "auto")


def moved_before_send(steps):
    """The reason to ask about a push, tag or guessed push that comes after a step that may move HEAD in the same line (any
    git command not known to keep HEAD, see git_steps): the stamp the hook checked is for the tree from before that step."""
    moved = None
    for kind, data, _ in steps:
        if kind == "moves":
            moved = moved or data
        elif kind in ("push", "tag", "guess") and moved:
            kind = "tag" if kind == "tag" else "push"
            return ["This %s follows %s in the same command, which may move HEAD. The verification stamp covers the code from before "
                    "%s. Approve only if %s brings nothing new; otherwise run %s, then make verify, then the %s."
                    % (kind, moved, moved, moved, moved, kind)]
    return []


def own_gate(root):
    """The repository's own tools/gates.py when it is another file with a hook than this one (a worktree on another branch),
    else None. Its rules may read facts this copy does not write, so it judges its own repository."""
    path = os.path.join(root, "tools", "gates.py")
    try:
        if os.path.samefile(path, os.path.abspath(__file__)):
            return None
        with open(path, encoding="utf-8") as fh:
            return path if "\ndef hook(" in fh.read() else None
    except OSError:
        return None


def child_env(**extra):
    """The environment of another copy: the same deadline, and no further session hand-off."""
    return dict(os.environ, GATES_DELEGATED="1", GATES_DEADLINE=repr(DEADLINE), **extra)


def blocks(text):
    """The block messages in a copy's stderr: each "Change gate blocked ..." line starts one, with the lines under it."""
    out = []
    for line in text.strip().splitlines():
        if line.startswith("Change gate blocked ") or not out:
            out.append(line)
        else:
            out[-1] += "\n" + line
    return out


def understood(out):
    """True when a copy's exit 0 output is what this gate passes on: nothing, or a JSON object with at most a string
    systemMessage and an ask (hookSpecificOutput exactly {hookEventName: PreToolUse, permissionDecision: ask,
    permissionDecisionReason: a text})."""
    if not out.strip():
        return True
    try:
        data = json.loads(out)
    except ValueError:
        return False
    if not isinstance(data, dict) or not set(data) <= {"systemMessage", "hookSpecificOutput"}:
        return False
    if "systemMessage" in data and not isinstance(data["systemMessage"], str):
        return False
    if "hookSpecificOutput" in data:
        h = data["hookSpecificOutput"]
        if not (isinstance(h, dict) and set(h) == {"hookEventName", "permissionDecision", "permissionDecisionReason"}
                and h["hookEventName"] == "PreToolUse" and h["permissionDecision"] == "ask"
                and isinstance(h["permissionDecisionReason"], str) and h["permissionDecisionReason"].strip()):
            return False
    return True


def judged_by(path, event, root):
    """Run another copy's hook on this repository alone (GATES_ONLY: it hands nothing on) and return its (problems, warnings,
    asks). Exit 2 passes its blocks on. Exit 0 passes on only output this gate understands (see understood); anything else,
    another exit code or running past the deadline is a problem, so the command is blocked."""
    try:
        p = subprocess.run([sys.executable, path, "hook"], input=json.dumps(event), stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                           text=True, env=child_env(GATES_ONLY=root), timeout=remaining())
    except subprocess.TimeoutExpired:
        return ["Change gate in %s did not end within the time of the hook (%d s), so the command is blocked" % (path, BUDGET)], [], []
    if p.returncode == 2:
        return blocks(p.stderr) or ["Change gate in %s blocked the command" % path], [], []
    if p.returncode != 0:
        return ["Change gate in %s ended with exit %s, so the command is blocked" % (path, p.returncode)], [], []
    if not understood(p.stdout):
        return ["Change gate in %s gave output this gate does not understand, so the command is blocked: %s"
                % (path, p.stdout.strip()[:200])], [], []
    out = json.loads(p.stdout) if p.stdout.strip() else {}
    warns = out.get("systemMessage", "").replace("Change gate warnings:\n", "", 1).splitlines()
    ask = (out.get("hookSpecificOutput") or {}).get("permissionDecisionReason")
    return [], warns, [ask] if ask else []


def delegate(path, event):
    """Run another copy's hook on the same input and pass its result on; anything but 0 or 2, or running past the deadline,
    blocks."""
    try:
        p = subprocess.run([sys.executable, path, "hook"], input=json.dumps(event), stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                           text=True, env=child_env(), timeout=remaining())
    except subprocess.TimeoutExpired:
        print("Change gate in %s did not end within the time of the hook (%d s), so the command is blocked" % (path, BUDGET), file=sys.stderr)
        return 2
    sys.stdout.write(p.stdout)
    sys.stderr.write(p.stderr)
    if p.returncode not in (0, 2):
        print("Change gate in %s ended with exit %s, so the command is blocked" % (path, p.returncode), file=sys.stderr)
        return 2
    return p.returncode


def hook(stdin):
    """Exit 2 (block) on a deny, a stale stamp or any failure: only exit 2 blocks a tool call, so the hook never ends otherwise.
    It ends within its budget: past the deadline it blocks."""
    global DEADLINE
    try:
        DEADLINE = float(os.environ["GATES_DEADLINE"])
    except (KeyError, ValueError):
        DEADLINE = time.time() + BUDGET
    try:
        event = json.load(stdin)
        if not isinstance(event, dict):
            raise GateError("the hook input is not a JSON object")
        if not os.environ.get("GATES_DELEGATED"):
            try:
                other = own_gate(toplevel(os.path.abspath(event.get("cwd") or os.getcwd())))
            except GateError:
                other = None
            if other:
                return delegate(other, event)
        return gate(event)
    except subprocess.TimeoutExpired:
        print("Change gate did not end within its time (%d s), so the command is blocked" % BUDGET, file=sys.stderr)
        return 2
    except Exception as e:  # fail closed: a crash must block, not exit 1
        print("Change gate could not run, so the command is blocked (%s: %s)" % (type(e).__name__, e), file=sys.stderr)
        return 2
    finally:
        DEADLINE = None


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    f = sub.add_parser("facts"); f.add_argument("-o", "--out")
    sub.add_parser("check")
    s = sub.add_parser("stamp"); s.add_argument("--test", type=int, required=True); s.add_argument("--check", type=int, required=True)
    s.add_argument("--tree", required=True, help="the tree when make verify started (gates.py tree)")
    sub.add_parser("tree")
    sub.add_parser("hook")
    push = sub.add_parser("pre-push")
    push.add_argument("remote", nargs="?")
    push.add_argument("url", nargs="?")
    a = ap.parse_args(argv)
    if a.cmd == "hook":
        return hook(sys.stdin)
    try:
        root = toplevel(os.getcwd())
        if a.cmd == "facts":
            data = facts(root)
            if a.out:
                write_json(a.out, data)
            else:
                print(json.dumps(data, indent=2, sort_keys=True))
            return 0
        if a.cmd == "stamp":
            return stamp(root, a.test, a.check, a.tree)
        if a.cmd == "pre-push":
            return pre_push(root, sys.stdin.read().splitlines(), a.remote, a.url)
        if a.cmd == "tree":
            print(worktree_tree(root))
            return 0
    except GateError as e:
        print("gates: %s" % e, file=sys.stderr)
        return 2
    rc, deny, warn = check(root)
    for text in (warn, deny):
        if text:
            print(text)
    print("gates: %s" % ("passed" if rc == 0 else "blocked" if rc == 1 else "could not run"))
    return rc


if __name__ == "__main__":
    sys.exit(main())
