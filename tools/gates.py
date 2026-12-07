#!/usr/bin/env python3
"""Change gates: the facts the rules in policy/gates.rego read, the verification stamp and the Claude Code hook. Standard library
only (Python 3.9).

  python3 tools/gates.py facts [-o FILE]       print the facts of the change against its base (JSON)
  python3 tools/gates.py check                 write build/gate-facts.json and run conftest on it (make gates)
  python3 tools/gates.py stamp --test N --check N
                                               write build/verify.json when both exit codes are 0, else remove it (make verify)
  python3 tools/gates.py hook                  PreToolUse hook: read the tool call on stdin, gate git commit, push and tag

The base is $GATE_BASE, else git merge-base HEAD origin/main. Values after the change come from the index, so staged files count
and unstaged edits do not.
"""
import argparse, json, os, re, shlex, shutil, subprocess, sys, tempfile, time

TOCS = ("CheckThat/CheckThat_Vanilla.toc", "CheckThat/CheckThat_Camelot.toc")
FACTS = os.path.join("build", "gate-facts.json")
STAMP = os.path.join("build", "verify.json")
INSTALL = "conftest is not installed. Install it (macOS: brew install conftest; else https://www.conftest.dev/install/) and retry."


class GateError(Exception):
    pass


def git(root, *args, ok=(0,)):
    p = subprocess.run(["git", "-C", root] + list(args), stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if p.returncode not in ok:
        raise GateError("git %s failed: %s" % (" ".join(args), p.stderr.strip()))
    return p.stdout


def toplevel(cwd):
    return git(cwd, "rev-parse", "--show-toplevel").strip()


def show(root, rev, path):
    """The text of path at rev (a commit, or "" for the index), or None when it is not there."""
    p = subprocess.run(["git", "-C", root, "show", "%s:%s" % (rev, path)], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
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


def schema_changes(old, new, path=()):
    """[(kind, JSON pointer)] for each property or definition removed, each type changed and each name added to required."""
    out = []
    if isinstance(old, dict) and isinstance(new, dict):
        if old.get("type") != new.get("type") and "type" in old:
            out.append(("retyped", pointer(path + ("type",))))
        if isinstance(old.get("required"), list) or isinstance(new.get("required"), list):
            had = set(old.get("required") or [])
            out += [("newly_required", pointer(path + ("required", n))) for n in (new.get("required") or []) if n not in had]
        for key in sorted(old):
            if key in ("type", "required"):
                continue
            if key not in new:
                if path and path[-1] in ("properties", "$defs", "definitions"):
                    out.append(("removed", pointer(path + (key,))))
                continue
            out += schema_changes(old[key], new[key], path + (key,))
    elif isinstance(old, list) and isinstance(new, list):
        for i, (a, b) in enumerate(zip(old, new)):
            out += schema_changes(a, b, path + (i,))
    return out


def schema_facts(root, base):
    out = []
    names = set()
    for rev in (base, ""):
        for line in git(root, "ls-tree" if rev else "ls-files", *(["--name-only", rev, "schema/"] if rev else ["schema/"])).splitlines():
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
# a sentence ends at ". " before an upper-case letter or a code span, so "1.3.0 is" and "1.3.0." inside a sentence stay whole
SENTENCE_END = re.compile(r"(?<=[.!?])\s+(?=[A-Z\x60])")


def headings(text):
    return re.findall(r"^## (\S+)", text or "", re.M)


def sentences(text):
    text = text.replace("**", "")
    return [s for s in SENTENCE_END.split(text.strip()) if s]


def changelog_facts(root, base, changed):
    old, new = show(root, base, "CHANGELOG.md"), show(root, "", "CHANGELOG.md") or ""
    had = set(headings(old))
    added = [h for h in headings(new) if h not in had]
    top = headings(new)[0] if headings(new) else None
    entries = []
    if added and top in added:
        section = re.split(r"^## .*$", new, flags=re.M)[1]
        for line in section.splitlines():
            if not line.startswith("- "):
                continue
            m = PREFIX.match(line)
            body = line[m.end():] if m else line[2:]
            entries.append({"text": line[:60], "prefix": m.group(1) if m else None,
                            "sentences": [{"words": len(s.split()), "start": " ".join(s.split()[:6])} for s in sentences(body)]})
    return {"edited": "CHANGELOG.md" in changed, "top_version": top, "new_headings": added, "entries": entries}


# Facts --------------------------------------------------------------------------------------------------------------------

def active_changes(root):
    d = os.path.join(root, "openspec", "changes")
    return sorted(n for n in os.listdir(d) if n != "archive" and os.path.isdir(os.path.join(d, n))) if os.path.isdir(d) else []


def facts(root):
    base = base_of(root)
    changed = sorted(set(git(root, "diff", "--cached", "--no-renames", "--name-only", base).splitlines()))
    tocs = {t: toc_version(show(root, "", t)) for t in TOCS}
    before, after = toc_version(show(root, base, TOCS[0])), tocs[TOCS[0]]
    vb, va = vtuple(before), vtuple(after)
    m = re.search(r"^checkthat:\s*(\S+)", show(root, "", "docs/agent-integration.md") or "", re.M)
    return {
        "base": base,
        "changed": changed,
        "active_changes": active_changes(root),
        "toc": tocs,
        "version": {"base": before, "head": after, "changed": any(v != before for v in tocs.values()),
                    "raised": bool(vb and va and va > vb), "major_raised": bool(vb and va and va[0] > vb[0])},
        "contract_version": m.group(1) if m else None,
        "changelog": changelog_facts(root, base, changed),
        "schemas": schema_facts(root, base),
    }


def write_json(path, data):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w") as fh:
        json.dump(data, fh, indent=2, sort_keys=True)
        fh.write("\n")


def check(root):
    """(exit code, deny text, warn text). Runs conftest on fresh facts; exit 2 when the gate cannot run."""
    try:
        path = os.path.join(root, FACTS)
        write_json(path, facts(root))
    except (GateError, OSError) as e:
        return 2, "gate facts failed: %s" % e, ""
    exe = shutil.which("conftest")
    if not exe:
        return 2, INSTALL, ""
    p = subprocess.run([exe, "test", "--no-color", "--all-namespaces", "--policy", os.path.join(root, "policy"), path],
                       cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    lines = p.stdout.splitlines()
    deny = "\n".join(l for l in lines if l.startswith("FAIL"))
    warn = "\n".join(l for l in lines if l.startswith("WARN"))
    if p.returncode not in (0, 1) or (p.returncode == 1 and not deny):
        return 2, "conftest failed:\n" + p.stdout, warn
    return p.returncode, deny, warn


# Stamp --------------------------------------------------------------------------------------------------------------------

def worktree_tree(root, add="-A"):
    """The tree of the working copy (tracked and untracked files that are not ignored; with add="-u" tracked files only), built with a temporary index.

    The temporary index holds the entries of the real one without their stat data, so `git add` hashes every file and never trusts a file time (a copied index can make a same-second, same-size edit look unchanged)."""
    tmp = tempfile.mkdtemp()
    try:
        env = dict(os.environ, GIT_INDEX_FILE=os.path.join(tmp, "index"))
        entries = subprocess.run(["git", "-C", root, "ls-files", "-s", "-z"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if entries.returncode:
            raise GateError("git ls-files failed: %s" % entries.stderr.decode(errors="replace").strip())
        steps = [(["update-index", "-z", "--index-info"], entries.stdout), (["add", add], None), (["write-tree"], None)]
        for args, data in steps:
            p = subprocess.run(["git", "-C", root] + args, env=env, input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            if p.returncode:
                raise GateError("git %s failed: %s" % (" ".join(args), p.stderr.decode(errors="replace").strip()))
        return p.stdout.decode().strip()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def stamp(root, test_rc, check_rc):
    path = os.path.join(root, STAMP)
    if os.path.exists(path):
        os.remove(path)
    if test_rc or check_rc:
        print("make verify failed (make test exit %d, make check exit %d): no stamp" % (test_rc, check_rc), file=sys.stderr)
        return 1
    data = {"tree": worktree_tree(root), "head": git(root, "rev-parse", "HEAD").strip(),
            "time": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "test": test_rc, "check": check_rc}
    write_json(path, data)
    print("verified: wrote %s for tree %s" % (STAMP, data["tree"]))
    return 0


def stamp_problem(root, commit=None):
    """None when build/verify.json records the tree of HEAD (or of the commit about to be made: "index" or "all"), else the reason."""
    try:
        with open(os.path.join(root, STAMP)) as fh:
            tree = json.load(fh).get("tree")
    except (OSError, ValueError):
        return "no verification stamp: run make verify, then retry"
    want = git(root, "rev-parse", "HEAD^{tree}").strip() if not commit else \
        worktree_tree(root, "-u") if commit == "all" else git(root, "write-tree").strip()
    if tree != want:
        return "the verification stamp is for another tree (files changed since make verify): run make verify, then retry"
    return None


# Hook ---------------------------------------------------------------------------------------------------------------------

def segments(command):
    """Simple commands in a shell line: split on ; & | ( ) and newlines outside quotes."""
    out, cur, quote, i = [], [], None, 0
    while i < len(command):
        c = command[i]
        if quote:
            cur.append(c)
            if c == "\\" and quote == '"' and i + 1 < len(command):
                cur.append(command[i + 1]); i += 1
            elif c == quote:
                quote = None
        elif c in "'\"":
            quote = c; cur.append(c)
        elif c == "\\" and i + 1 < len(command):
            cur.append(c); cur.append(command[i + 1]); i += 1
        elif c in ";&|()\n":
            out.append("".join(cur)); cur = []
        else:
            cur.append(c)
        i += 1
    out.append("".join(cur))
    return [s for s in out if s.strip()]


GIT_VALUE_OPTS = ("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path", "--config-env")


def git_actions(command):
    """The gated git actions a shell line runs: a subset of {'commit', 'push', 'tag'}."""
    found = set()
    for seg in segments(command):
        try:
            words = shlex.split(seg)
        except ValueError:
            words = seg.split()
        while words and (re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*=.*", words[0]) or words[0] in ("env", "command", "exec", "time", "nice")):
            words.pop(0)
        if not words or os.path.basename(words[0]) != "git":
            continue
        i = 1
        while i < len(words) and words[i].startswith("-"):
            i += 2 if words[i] in GIT_VALUE_OPTS else 1
        if i >= len(words):
            continue
        sub, rest = words[i], words[i + 1:]
        if sub in ("commit", "push"):
            found.add(sub)
            if sub == "commit" and any(w == "--all" or re.fullmatch(r"-[^-mFcCtS]*a.*", w) for w in rest):
                found.add("all")
        elif sub == "tag" and not ({"-l", "--list"} & set(rest)):
            args, j = [], 0
            while j < len(rest):
                if rest[j] in ("-m", "-F", "-u", "--message", "--file", "--local-user", "--cleanup", "--sort", "--format"):
                    j += 2; continue
                if not rest[j].startswith("-"):
                    args.append(rest[j])
                j += 1
            if args:
                found.add("tag")
    return found


def hook(stdin):
    try:
        event = json.load(stdin)
        command = event.get("tool_input", {}).get("command") or ""
    except (ValueError, AttributeError):
        return 0
    actions = git_actions(command)
    if not actions:
        return 0
    try:
        root = toplevel(event.get("cwd") or os.getcwd())
    except GateError as e:
        print("change gate: %s" % e, file=sys.stderr)
        return 2
    rc, deny, warn = check(root)
    problems = [deny] if rc else []
    if actions & {"push", "tag"}:
        try:
            p = stamp_problem(root, ("all" if "all" in actions else "index") if "commit" in actions else None)
        except GateError as e:
            p = str(e)
        if p:
            problems.append("STAMP: " + p)
    if problems:
        print("Change gate blocked %s:\n%s" % ("/".join(sorted(actions - {"all"})), "\n".join(problems)), file=sys.stderr)
        return 2
    if warn:
        print(json.dumps({"systemMessage": "Change gate warnings:\n" + warn}))
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    f = sub.add_parser("facts"); f.add_argument("-o", "--out")
    sub.add_parser("check")
    s = sub.add_parser("stamp"); s.add_argument("--test", type=int, required=True); s.add_argument("--check", type=int, required=True)
    sub.add_parser("hook")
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
            return stamp(root, a.test, a.check)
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
