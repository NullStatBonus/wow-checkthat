"""Set up pinned level 9 Blizzard UI sources and check new models against a trusted baseline."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import csv
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

import coverage as cov
import corpus_scan as corpus
import ct
import slots

ROOT = Path(__file__).resolve().parents[1]
REMOTE = "https://github.com/Gethe/wow-ui-source.git"
PINS = {
    "era": ("wus-classic_era", "7ad9be457306c17e91c6a4dac64a4c118342c41d"),
    "forever": ("wus-forever", "2b3f09328bec9bc7ccc08aa3a15090d0307d86ac"),
}


def git(path, *args, local=False):
    # A Git hook names its own repository in these variables. They would send every command there.
    env = {k: v for k, v in os.environ.items() if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY")}
    if local:
        env.update(GIT_ALLOW_PROTOCOL="", GIT_OPTIONAL_LOCKS="0")
    return subprocess.check_output(["git", "-C", path, *args], text=True, env=env).strip()


def cached(client):
    """The download of one pinned client, outside every install. A new pin gets its own folder."""
    return Path(os.path.realpath(os.environ.get("CT_UI_CACHE") or os.path.join(slots.cache(), "ui"))) / f"{client}-{PINS[client][1][:12]}"


def downloads(client):
    """Every version of a client that download put in the cache folder."""
    folder = cached(client).parent
    return sorted(p for p in folder.glob(f"{client}-*") if re.fullmatch(client + "-[0-9a-f]{12}", p.name) and p.is_dir())


def remove(folder):
    def writable(function, path, _):  # Git marks its object files read-only, and Windows then refuses to delete them
        if function not in (os.unlink, os.rmdir):
            raise
        os.chmod(path, stat.S_IRWXU)
        function(path)
    shutil.rmtree(folder, onerror=writable)


def lock(client, path):
    """Hold the setup lock of one folder. One run downloads and the others wait for it."""
    path.parent.mkdir(parents=True, exist_ok=True)
    held, told = slots._lock(str(path) + ".lock", strict=True), False
    while held is None:
        if not told:
            print(f"{client}: another run is preparing {path}, waiting for it", file=sys.stderr)
            told = True
        time.sleep(0.2)
        held = slots._lock(str(path) + ".lock", strict=True)
    return held


def download(client, path):
    """Check out one pinned client in path, or verify the copy that is there."""
    _, pin = PINS[client]
    build = json.loads((ROOT / "tools/clients" / f"{client}.json").read_text(encoding="utf-8"))["build"]
    if not shutil.which("git"):
        raise ValueError("Git is not installed, and the download of Blizzard's UI code needs it")
    held = None
    try:
        held = lock(client, path)
    except OSError as exc:
        if not path.exists():  # a shared copy can be read-only
            raise ValueError(f"{client}: cannot write to {path.parent} ({exc}). Set CT_UI_CACHE to another folder") from exc
    try:
        present = path.exists()
        if not present:
            for left in path.parent.glob(f".{path.name}.download-*"):  # an earlier download that was stopped
                try:
                    remove(left)
                except OSError as exc:
                    print(f"{client}: cannot delete {left}, an earlier download that was stopped ({exc})", file=sys.stderr)
            print(f"{client}: downloading Blizzard's UI code (about 50 MB, once for each game version)", file=sys.stderr)
        try:
            checkout(path, pin, build)
        except (ValueError, OSError, subprocess.CalledProcessError) as exc:
            why = "Git gave the error above" if isinstance(exc, subprocess.CalledProcessError) else exc
            if present:
                raise ValueError(f"{client}: cannot use the copy at {path}: {why}. Delete the folder or move it aside, then run this command again") from exc
            raise ValueError(f"{client}: the download from {REMOTE} failed: {why}. Check the network and the free disk space, then run this command again") from exc
    finally:
        if held is not None:
            os.close(held)


def checkout(path, pin, build):
    if not path.exists():
        with tempfile.TemporaryDirectory(prefix=f".{path.name}.download-", dir=path.parent) as tmp:
            git(tmp, "init", "-q")
            git(tmp, "config", "core.longpaths", "true")
            git(tmp, "config", "core.autocrlf", "false")  # the same bytes on Windows
            git(tmp, "remote", "add", "origin", REMOTE)
            git(tmp, "sparse-checkout", "set", "--no-cone", "*.lua", "*.toc", "*.xml", "/version.txt")
            # Offline git status can inspect blobs outside the sparse working tree.
            git(tmp, "fetch", "-q", "--depth=1", "origin", pin)
            git(tmp, "checkout", "-q", "--detach", pin)
            checkout(Path(tmp), pin, build)
            Path(tmp).rename(path)
        return
    verify_checkout(path, pin, build)


def verify_checkout(path, pin, build):
    if git(path, "rev-parse", "HEAD", local=True) != pin:
        raise ValueError(f"{path}: expected commit {pin}")
    if git(path, "show", "HEAD:version.txt", local=True) != build:
        raise ValueError(f"{path}: expected census build {build}")
    if git(path, "status", "--porcelain", "--untracked-files=all", local=True):
        raise ValueError(f"{path}: modified checkout")
    files = git(path, "ls-files", "-v", local=True).splitlines()
    if any((line[0] == "S" or line[0].islower()) and line.lower().endswith((".lua", ".xml", ".toc"))
           for line in files):
        raise ValueError(f"{path}: incomplete sparse checkout")
    if not any(line.startswith("H Interface/AddOns/") and line.lower().endswith(".lua") for line in files):
        raise ValueError(f"{path}: no Blizzard UI Lua files")


def verified_pins(clients=None):
    """Verify selected local UI checkouts, defaulting to every configured pin."""
    def verify(client):
        _, pin = PINS[client]
        key = "CT_UI_SOURCE_" + client.upper()
        source = os.environ.get(key)
        if not source or not (Path(source) / ".git").exists():
            raise ValueError(f"{key}: expected an existing pinned UI source checkout. Run ct setup --ui-source {client} and set the variable it prints")
        version = json.loads((ROOT / "tools/clients" / f"{client}.json").read_text())["build"]
        try:
            verify_checkout(Path(source), pin, version)
        except ValueError as exc:
            raise ValueError(f"{key}: {exc}") from exc
        except (OSError, subprocess.CalledProcessError) as exc:
            raise ValueError(f"{key}: could not verify checkout at {source}") from exc
        return pin

    return ct.by_client(PINS if clients is None else clients, verify)


def ready(clients, level=10):
    """{client: folder} of verified pinned code for offline level 10 and up (level is for the message): the configured checkout, build/ of this checkout or the download of
    ct setup --ui-source. Nothing is downloaded here. Raises ValueError with the setup command when a client has none."""
    def find(client):
        folder, pin = PINS[client]
        build = json.loads((ROOT / "tools/clients" / f"{client}.json").read_text(encoding="utf-8"))["build"]
        problems = []
        for path in (os.environ.get("CT_UI_SOURCE_" + client.upper()), ROOT / "build" / folder, cached(client)):
            if path and (Path(path) / ".git").exists():
                try:
                    verify_checkout(Path(path), pin, build)
                    return str(Path(path).resolve())
                except (ValueError, OSError, subprocess.CalledProcessError) as exc:
                    problems.append(str(exc) if isinstance(exc, ValueError) else f"{path}: could not verify the checkout")
        raise ValueError(f"offline level {level} runs Blizzard's own UI code, and the code for {client} is not set up"
                         + (" (" + "; ".join(problems) + ")" if problems else "")
                         + f". Run once: ct setup --ui-source {client}. To run without the code, name level 9 (level = 9 in a test, level: 9 in a plan's offline block)")
    return ct.by_client(clients, find)


def unchanged(client, path):
    """Fail when the verified code changed while a run read it: a reload then loaded something else."""
    build = json.loads((ROOT / "tools/clients" / f"{client}.json").read_text(encoding="utf-8"))["build"]
    try:
        verify_checkout(Path(path), PINS[client][1], build)
    except (ValueError, OSError, subprocess.CalledProcessError) as exc:
        raise ValueError(f"Blizzard's UI code for {client} changed during the run, so its results do not count ({exc}). "
                         f"Delete {path}, run ct setup --ui-source {client} and test again") from exc


def check_layouts(build):
    with tempfile.TemporaryDirectory(dir=build) as tmp:
        generated = Path(tmp) / "slice-layouts.json"
        subprocess.run(["luajit", "tools/slice_layouts.lua", build / PINS["era"][0],
                        build / PINS["forever"][0], generated], cwd=ROOT, check=True)
        if generated.read_bytes() != (ROOT / "tools/clients/slice-layouts.json").read_bytes():
            raise ValueError("slice-layouts.json differs from the pinned UI sources. See docs/maintaining.md")


def check_absent(build):
    with tempfile.TemporaryDirectory(dir=build) as tmp:
        generated = Path(tmp) / "absent-names.json"
        subprocess.run(["luajit", "tools/absent_names.lua", build / PINS["era"][0],
                        build / PINS["forever"][0], generated], cwd=ROOT, check=True)
        if generated.read_bytes() != (ROOT / "tools/clients/absent-names.json").read_bytes():
            raise ValueError("absent-names.json differs from the pinned UI sources. See docs/maintaining.md")

def check_templates(build):
    command = ["luajit", "tools/templates_from_source.lua"]
    command.extend(f"{client}={build / folder}" for client, (folder, _) in PINS.items())
    with tempfile.TemporaryDirectory(dir=build) as tmp:
        generated = Path(tmp) / "templates.json"
        # Keep -o last so the extractor reads the committed legacy definitions first.
        subprocess.run([*command, "-o", str(generated)], cwd=ROOT, check=True)
        if generated.read_bytes() != (ROOT / "tools/clients/templates.json").read_bytes():
            raise ValueError("templates.json differs from the pinned UI sources. See docs/maintaining.md")


def require_source(client, rows):
    count = sum(source == "Blizzard UI Lua" for _, source in rows.values())
    if not count:
        raise ValueError(f"{client}: no Blizzard UI Lua providers loaded")
    return f"{client}: {count} Blizzard UI Lua providers"


def source_losses(before, after):
    losses = cov.inventory_losses({key: row[0] for key, row in before.items()},
                                  {key: row[0] for key, row in after.items()})
    hook = ("defaulted", "client hook (nothing)")
    return sorted(set(losses) | {key for key, row in before.items() if row == hook and after.get(key) != hook})


def overlaps(source, after, before):
    return sorted(key for key, kind in after.items()
                  if kind in ("modeled", "measured") and before.get(key) not in ("modeled", "measured")
                  and (source[key][0] in ("modeled", "measured") or
                       source[key][1] in ("client hook (nothing)", "blizzard-ui (nothing)")))


def call_names(src):
    """Candidate direct Lua calls. Keep receiver methods distinct from globals."""
    code, _ = corpus.lex_lua(src)
    return code_calls(code)


def code_calls(code):
    reads = corpus.global_reads(code) - {"function"}
    code = re.sub(r"\bfunction\s+[\w.:\s]+\(", "function(", code)
    calls = {("widgetMethods", name) for name in corpus.METHOD.findall(code)}
    for name in re.findall(r"(?<![\w.:])([A-Za-z_]\w*(?:\s*\.\s*\w+)*)\s*\(", code):
        name = re.sub(r"\s+", "", name)
        if name.startswith("_G."):
            name = name[3:]
        elif name.split(".", 1)[0] not in reads:
            continue
        if "." not in name:
            calls.add(("api", name))
        else:
            calls.add(("cApi" if name.startswith("C_") else "tableMethods", name))
    return calls


def gap_evidence(out, client, root, files, gaps, refs, event_scope=None, verified=None, *, catalog_scope=None):
    """Static leads only. A source match proves neither availability nor behavior."""
    bindings = {}
    flavor = {"era": "Vanilla", "forever": "Camelot"}[client]
    xml = root / "Blizzard_FrameXML" / f"Bindings_{flavor}.xml"
    if xml.exists():
        for binding in ET.parse(xml).iter("Binding"):
            for key in call_names(binding.text or "") & gaps.keys():
                bindings.setdefault(key, set()).add(binding.attrib["name"])

    # Search the whole pinned tree, including files excluded by a TOC or loader slice.
    # Skip lexing files without a candidate. Confirm each hit outside strings and comments.
    names = {name for category, name in gaps if category != "widgetMethods"}
    definition = re.compile(r"^(?:function\s+([\w.:]+)\s*\(|([\w.]+)\s*=\s*function\s*\()", re.M)

    def matches(src):
        return {(a or b).replace(":", ".") for a, b in definition.findall(src)} & names

    reports = {}
    for label, scope in (("event", event_scope), ("catalog-event", catalog_scope)):
        if scope is None:
            continue
        rows = {name: ("active", "") for name in scope["active"]}
        for status in ("deferred", "restricted"):
            rows.update((name, (status, gate)) for name, gate in scope[status + "By"].items())
        reports[label] = rows
    events = set().union(*reports.values())
    if reports:
        manifest = json.loads((ROOT / "tools/events" / f"{client}.json").read_text())
        if manifest["client"] != client or manifest["source"] != f"Gethe/wow-ui-source {PINS[client][1]}":
            raise ValueError(f"{client}: event manifest does not match UI source pin")
        weights = json.loads(Path(cov.USAGE).read_text())["usage"][client]["events"]

    # A single candidate scan avoids a large alternation for the full catalog.
    event_literal = re.compile(r"""["'\[]([A-Z][A-Z0-9_]*)(?=["'\]])""")

    def has_event(src):
        return events and any(m[1] in events for m in event_literal.finditer(src))

    # Match the last identifier first so spaced namespace calls are candidates too.
    leaves = {name.rsplit(".", 1)[-1] for _, name in gaps}
    candidate = re.compile(r"\b(?:" + "|".join(map(re.escape, sorted(leaves))) + r")\b") if leaves else None
    other_calls, handlers = {}, {}
    loaded, other, loaded_events, other_events = {}, {}, {}, {}
    for path in root.rglob("*.lua"):
        src = path.read_text(encoding="utf-8-sig", errors="replace")
        rel = path.relative_to(root).as_posix()
        scan_calls = files.get(rel) != "loaded" and candidate and candidate.search(src)
        if not scan_calls and not matches(src) and not has_event(src):
            continue
        definitions, literals = (loaded, loaded_events) if files.get(rel) == "loaded" else (other, other_events)
        code, strings = corpus.lex_lua(src)
        if scan_calls:
            for key in gaps.keys() & code_calls(code):
                other_calls.setdefault(key, set()).add(rel)
        for name in matches(code):
            definitions.setdefault(name, set()).add(rel)
        if not rel.startswith("Blizzard_APIDocumentationGenerated/"):
            for name in events.intersection(strings):
                literals.setdefault(name, set()).add(rel)

    # XML scripts may be virtual, gated or never instantiated. Keep these
    # leads separate even when the loader read the surrounding XML file.
    xml_events = {}
    for path in root.rglob("*.xml") if candidate or catalog_scope is not None else ():
        src = path.read_text(encoding="utf-8-sig", errors="replace")
        if not (candidate and candidate.search(src)) and not (catalog_scope is not None and has_event(src)):
            continue
        try:
            tree = ET.fromstring(src)
        except ET.ParseError as exc:
            raise ValueError(f"Cannot check XML handlers in {path}: {exc}") from exc
        for node in tree.iter():
            if not re.fullmatch(r"Script|On[A-Z]\w*|PreClick|PostClick", node.tag.rsplit("}", 1)[-1]):
                continue
            body = node.text or ""
            if "function" in node.attrib:
                body = node.attrib["function"] + "()"
            if catalog_scope is not None and has_event(body):
                for name in events.intersection(corpus.lex_lua(body)[1]):
                    xml_events.setdefault(name, set()).add(path.relative_to(root).as_posix())
            if candidate and candidate.search(body):
                for key in gaps.keys() & call_names(body):
                    handlers.setdefault(key, set()).add(path.relative_to(root).as_posix())

    for label, rows in reports.items():
        with (out / f"{client}-{label}-gap-evidence.csv").open("w", newline="") as stream:
            writer = csv.writer(stream)
            writer.writerow(["build", "name", "scope", "gate", "addonFamilies", "contract", "required",
                             "payload", "loadedReferences", "otherReferences"] +
                            (["xmlHandlers"] if label == "catalog-event" else []))
            for name, (status, gate) in rows.items():
                row = manifest["events"].get(name, {})
                contract = "documented" if "payload" in row else "registration" if row else "unknown"
                paths = [loaded_events, other_events]
                if label == "catalog-event":
                    paths.append(xml_events)
                writer.writerow([manifest["build"], name, status, gate, weights.get(name, [0])[0], contract,
                                 row.get("required"), row.get("payload"),
                                 *("|".join(sorted(group.get(name, ()))) for group in paths)])

    if verified is None:
        verified = cov.verified_loads(client, root.parent.parent, gaps)
    with (out / f"{client}-gap-evidence.csv").open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(["category", "name", "source", "callers", "bindings", "loadedDefinitions", "otherDefinitions",
                         "verifiedAfterLoad", "otherCallers", "xmlHandlers"])
        for key, source in sorted(gaps.items()):
            name = key[1] if key[0] != "widgetMethods" else None
            groups = (refs.get(key, ()), bindings.get(key, ()), loaded.get(name, ()), other.get(name, ()))
            writer.writerow([*key, source, *("|".join(sorted(group)) for group in groups), verified.get(key, ""),
                             "|".join(sorted(other_calls.get(key, ()))), "|".join(sorted(handlers.get(key, ())))])


def report_calls(out, client, root, files, event_scope=None, verified=None, *, catalog_scope=None):
    if "loaded" not in files.values():
        raise ValueError(f"{client}: no loaded UI files reported")
    with (out / f"{client}-inventory.csv").open() as stream:
        unresolved = {(r["category"], r["name"]): r["source"] for r in csv.DictReader(stream)
                      if not r["deferredBy"] and r["class"] not in ("modeled", "measured")
                      and r["source"] != "client hook (nothing)"}
    gaps = {key for key, source in unresolved.items() if source != "blizzard-ui (nothing)"}
    refs = {}
    with (out / f"{client}-ui-files.csv").open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(["status", "path"])
        for path, status in sorted(files.items()):
            writer.writerow([status, path])
            if status == "loaded":
                src = (root / path).read_text(encoding="utf-8-sig")
                for key in gaps & call_names(src):
                    refs.setdefault(key, []).append(path)
    with (out / f"{client}-ui-calls.csv").open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(["category", "name", "files", "paths"])
        for key in sorted(refs, key=lambda k: (-len(refs[k]), k)):
            writer.writerow([*key, len(refs[key]), "|".join(refs[key])])
    gap_evidence(out, client, root, files, unresolved, refs, event_scope, verified, catalog_scope=catalog_scope)
    return f"{client}: {len(refs)} active gaps referenced in loaded UI files"


def prepare(client, build, helpers):
    """Verify or download one pinned client. A source checkout keeps the copy make ui-source put in build."""
    folder, pin = PINS[client]
    surface = json.loads((ROOT / "tools/clients" / (client + ".json")).read_text())
    key = "CT_UI_SOURCE_" + client.upper()
    configured, own = os.environ.get(key), cached(client)
    # A path into the cache comes from an earlier setup. It can name the commit of another toolkit version.
    ours = configured and Path(configured).resolve().parent == own.parent and re.fullmatch(client + "-[0-9a-f]{12}", Path(configured).name)
    if configured and not ours:
        verified_pins([client])
        path = Path(configured).resolve()
    else:
        path = build / folder if not ours and (build / folder).exists() else own
        download(client, path)
        if ours and Path(configured).resolve() != own:
            print(f"{client}: {key} names another version. Replace it with the line below", file=sys.stderr)
        for other in downloads(client):
            if other != own:
                print(f"{client}: {other} is another version. You can delete it when no other CheckThat uses it", file=sys.stderr)
    try:
        rows = cov.probe(client, sorted(cov.inventory_names(surface)), env=dict(os.environ, **{key: str(path)}))
    except FileNotFoundError as exc:
        raise ValueError(f"LuaJIT is not installed, and the check of Blizzard's UI code needs it. The code is in {path}") from exc
    except subprocess.CalledProcessError as exc:
        raise ValueError(f"{client}: LuaJIT could not check the code in {path}. Its error is above") from exc
    print(require_source(client, rows))
    verified = cov.verified_loads(client, path, {("api", name) for name in helpers if ("api", name) in rows})
    for name in helpers:
        matches = [(category, kind, source) for (category, label), (kind, source) in rows.items() if label == name]
        if not matches:
            print(f"{name}: unclassified")
        for category, kind, source in matches:
            print(f"{category} {name}: {kind} ({source})")
            if (category, name) in verified:
                print(f"{category} {name} after load: {verified[category, name]}")
    print(f"{client}: verified {surface['build']} at {pin}")
    print(f"{key}={path}")


def support_scope(client, build, targets):
    """Project planning decisions onto trace targets without changing provider credit."""
    policy = json.loads((ROOT / "tools/gap-scope.json").read_text(encoding="utf-8"))[client]
    current = set(targets)
    reviewed = set()
    result = {"build": build}
    for group in ("required", "deferred", "excluded", "limited"):
        names = policy[group]
        if len(set(names)) != len(names) or reviewed.intersection(names):
            raise ValueError(f"duplicate {client} support decision")
        reviewed.update(names)
        result[group] = sorted(current.intersection(names)) if build == policy["build"] else []
    result["unreviewed"] = sorted(current - reviewed if build == policy["build"] else current)
    result["noLongerListed"] = sorted(reviewed - current)
    return result


def write_support_scope(out):
    from trace_gaps import candidates, client_build

    summary = {}
    for client in PINS:
        build = client_build(client)
        scope = support_scope(client, build, candidates(out, client, build, allow_empty=True))
        summary[client] = scope
        print(f"{client} support: " + ", ".join(f"{len(names)} {key}" for key, names in scope.items() if key != "build"))
    (out / "support-scope.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--prepare", choices=[*PINS, "both"], help="download or verify a pinned client and check level 9 providers")
    parser.add_argument("--helper", action="append", default=[], help="show a census name with --prepare (repeatable)")
    modes.add_argument("--verify", action="store_true", help="check that both configured checkouts match their pins, and stop")
    modes.add_argument("--base", type=Path, help="trusted pre-change checkout with matching censuses")
    modes.add_argument("--toolkit", metavar="ZIP", help="also verify the packaged toolkit against the same pinned checkouts")
    args = parser.parse_args(argv)
    if args.helper and not args.prepare:
        parser.error("--helper needs --prepare")
    if args.verify:
        for client, pin in verified_pins().items():
            print(f"{client}: verified {pin}")
        return 0
    base = args.base
    build = ROOT / "build"
    if args.prepare:
        cov.load_env()
        for client in PINS if args.prepare == "both" else [args.prepare]:
            prepare(client, build, args.helper)
        return 0
    build.mkdir(exist_ok=True)

    def setup(client):
        folder, pin = PINS[client]
        name = Path("tools/clients") / (client + ".json")
        version = json.loads((ROOT / name).read_text())["build"]
        if base and json.loads((base / name).read_text())["build"] != version:
            raise ValueError(f"{client}: baseline needs build {version}")
        download(client, build / folder)
        return version

    env = {}
    for client, version in ct.by_client(PINS, setup).items():
        folder, pin = PINS[client]
        env["CT_UI_SOURCE_" + client.upper()] = str(build / folder)
        print(f"{client}: verified {version} at {pin}")
    check_templates(build)
    check_layouts(build)
    check_absent(build)
    os.environ.update(env)
    if args.toolkit:
        # The packaged runner validates these pins itself. It needs no generated inventory.
        cmd = [sys.executable, "tools/verify_toolkit.py", "--ui-source", args.toolkit]
        with ThreadPoolExecutor(max_workers=1) as pool:
            package = pool.submit(subprocess.run, cmd, cwd=ROOT, env=dict(os.environ), check=True)
            status = verify_inventory(build, base)
            package.result()
    else:
        status = verify_inventory(build, base)
    if status:
        return status
    settings = build / "ui-source.env"
    settings.write_text("".join(f"{key}={value}\n" for key, value in env.items()))
    print(f"Use CT_ENV={settings} with ct offline or ct test")
    return 0


def verify_inventory(build, base):
    import evidence
    import level_gaps
    import window_report
    for report in (window_report, level_gaps, evidence):
        report.verify({client: pin for client, (_, pin) in PINS.items()})
    for module, case in (("blizzlua", "logout cancellation and browser dispatch"),
                         ("uisource", "Blizzard auction categories"),
                         ("idle", "pinned group manager")):
        subprocess.run(["luajit", "tests/run.lua", f"tests/test_level9_{module}.lua", case],
                       cwd=ROOT, env=dict(os.environ, CT_UI_SOURCE_ALLOW_TESTS="1"), check=True)
    out = build / "coverage-ui"
    ui_files = {}
    selection = [option for client in PINS for option in ("--client", client)]
    if cov.main(["--inventory", "--out", str(out), "--top", "0", *selection], ui_files=ui_files):
        return 1

    def inspect(client):
        with (out / (client + "-inventory.csv")).open() as stream:
            rows = {(r["category"], r["name"]): (r["class"], r["source"]) for r in csv.DictReader(stream)}
        messages = [require_source(client, rows)]
        scope = json.loads((out / f"{client}.json").read_text())["inventoryScope"]
        messages.append(report_calls(out, client, build / PINS[client][0] / "Interface/AddOns", ui_files[client],
                                     scope["eventGaps"], {("api", name): result for name, result in scope["verifiedAfterLoad"].items()},
                                     catalog_scope=scope["catalogEventGaps"]))
        failures = []
        if base:
            # Compare the same optional methods on both pins, including a
            # baseline where the panel was absent from the login census.
            choices = cov.choice_inventory(client, base) | cov.choice_inventory(client, ROOT)
            before = cov.standalone_inventory(client, base, choices=choices)
            after = cov.standalone_inventory(client, ROOT, choices=choices)
            if choices:
                rows.update(cov.probe(client, sorted(choices)))
            if before.keys() != after.keys():
                raise ValueError(f"{client}: baseline inventory differs")
            source = cov.probe(client, sorted(before), root=base, env=os.environ)
            messages.append(require_source(client, source))
            if source.keys() != before.keys():
                raise ValueError(f"{client}: incomplete baseline probe")
            for key in source_losses(source, rows):
                failures.append(f"{client}: {key} source regression from {source.get(key)} to {rows.get(key)}")
            for key in overlaps(source, after, before):
                failures.append(f"{client}: {key[1]} already supplied by {source[key][1]}")
        return messages, failures

    failed = False
    for messages, failures in ct.by_client(PINS, inspect).values():
        for line in messages + failures:
            print(line)
        failed |= bool(failures)
    if failed:
        return 1
    write_support_scope(out)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        raise SystemExit(f"ERROR: {error}")  # tools/main_report.py finds this line in the job log
