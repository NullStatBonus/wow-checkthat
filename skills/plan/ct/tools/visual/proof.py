"""Reconcile independently declared card checks against a paused level 9 scenario."""
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import xml.etree.ElementTree as ET

from ct import CLIENT_ALIAS, addon_tocs

from .assets import Assets
from .live import validate
from .session import HERE, Session


def obligations(plan, cards):
    if plan.get("ct") != 2:
        raise ValueError("visual verification requires a ct: 2 plan")
    steps = {s["id"]: s for section in plan["sections"] for s in section["steps"]}
    expected = {}
    for client, rows in cards.items():
        applicable = {sid for sid, step in steps.items()
                      if not step.get("clients") or CLIENT_ALIAS[client] in step["clients"]}
        routed = [row["id"] for row in rows]
        if set(routed) != applicable or len(routed) != len(applicable):
            raise ValueError(f"{client}: missing, stale or repeated visual card")
        for row in rows:
            sid = row["id"]
            spec = steps[sid]["visual"]
            if "exclude" in spec:
                row["visualExcluded"] = spec["exclude"]
                continue
            if not row.get("scenario") or row.get("liveOnly") or not row.get("check"):
                raise ValueError(f"{client} {sid}: a rendered claim needs an observed scenario assertion")
            key = client, row["scenario"], sid
            if key in expected:
                raise ValueError(f"{client} {sid}: repeated visual obligation")
            expected[key] = spec
        if not any(k[0] == client for k in expected):
            raise ValueError(f"{client}: no rendered checks declared")
    if not expected:
        raise ValueError("empty visual verification request")
    return expected


def reconcile(expected, observations, runs):
    """A screenshot or an unacknowledged browser event cannot prove a callback."""
    results = []
    for (client, scenario, card), spec in expected.items():
        matches = [r for r in observations if (r["client"], r["scenario"], r["card"]) == (client, scenario, card)]
        case = dict(client=client, scenario=scenario, card=card, status="incomplete", checks=[],
                    detail="Missing or repeated checkpoint")
        results.append(case)
        if len(matches) != 1:
            continue
        seen = matches[0]
        case.update(seen, status="incomplete")
        checks = seen["checks"]
        defect = next((c for c in checks if c["status"] == "fail"), None)
        blocked = next((c for c in checks if c["status"] != "pass"), None)
        if defect or blocked:
            case.update(status="fail" if defect else "incomplete", detail=(defect or blocked)["detail"])
            continue
        if [c["id"] for c in checks] != [c["id"] for c in spec["checks"]]:
            case["detail"] = "Rendered assertions do not match the declaration"
            continue
        matching = [r for r in runs if r["client"] == client and r["name"] == seen["name"]
                    and r.get("file") == seen.get("file") and r.get("build") == seen.get("build")]
        if len(matching) != 1 or not matching[0]["steps"] or matching[0]["steps"][-1]["kind"] != "end":
            case["detail"] = "Missing, repeated or unfinished Lua run for this client build"
            continue
        traces = [(r, s) for r in runs if r["client"] == client
                  for s in r["steps"] if s["kind"] == "verified"
                  and s["label"] == card and s["scenario"] == scenario]
        if len(traces) != 1 or traces[0][0] is not matching[0] or traces[0][1]["targetId"] != seen["targetId"]:
            case["detail"] = "Missing, stale or duplicate Lua acknowledgement"
            continue
        if "input" in spec:
            event = seen.get("event", {})
            if (event.get("op") != "click" or event.get("id") != seen["targetId"]
                    or traces[0][1].get("callbacks") != spec["input"]["callbacks"]):
                case.update(status="fail", detail="Click and callback do not agree")
                continue
            case["callbacks"] = traces[0][1]["callbacks"]
        elif "event" in seen:
            case.update(status="fail", detail="Unexpected browser input")
            continue
        case.update(status="pass", detail="Rendered checks and Lua checkpoint agree")
    return results


def junit(report):
    """Publish card attribution without copying displayed text or private paths."""
    suite = ET.Element("testsuite", name="CheckThat rendered cards")
    failed = 0
    complete = True
    for index, plan in enumerate(report["plans"], 1):
        visual = plan.get("visual", {})
        cases = visual.get("cases", [])
        keys = {(c["client"], c["card"]) for c in cases}
        complete &= bool(visual.get("complete") and cases
                         and visual.get("expected") == len(cases) == len(keys))
        for case in cases:
            group = f"plan{index}.{case['client']}.{case['scenario']}"
            test = ET.SubElement(suite, "testcase", classname=group, name=case["card"])
            if case["status"] != "pass":
                failed += 1
                ET.SubElement(test, "failure", type=case["status"], message="See private visual report")
    if not len(suite) or ((not report["ready"] or not complete) and not failed):
        failed += 1
        ET.SubElement(ET.SubElement(suite, "testcase", name="handoff"), "failure", message="Unverified")
    suite.set("tests", str(len(suite)))
    suite.set("failures", str(failed))
    return ET.tostring(suite, encoding="unicode") + "\n"


def toc_digest(root, selected):
    """Include transitive dependencies and shared files without scanning unrelated addons."""
    digest = hashlib.sha256()
    if not selected:
        return digest.digest()
    command = ["luajit", str(HERE / "inputs.lua"), root.parent.as_posix()]
    for pair in sorted(selected):
        command.extend(pair)
    try:
        result = subprocess.run(command, cwd=HERE.parents[1], capture_output=True, timeout=30)
    except subprocess.TimeoutExpired as exc:
        raise ValueError("Timed out reading visual dependencies") from exc
    if result.returncode:
        raise ValueError("Cannot read visual dependencies: " + result.stderr.decode(errors="replace")[:300])
    for name in sorted(result.stdout.split(b"\0")):
        if name:
            path = Path(os.fsdecode(name))
            digest.update(path.relative_to(root.parent).as_posix().encode() + b"\0")
            digest.update(hashlib.sha256(path.read_bytes()).digest() if path.is_file() else b"missing")
    return digest.digest()


def fingerprint(addon, extra, clients):
    """Identify the checkout actually being exercised, including uncommitted UI changes."""
    root = Path(addon).resolve()
    digest = hashlib.sha256()
    types = {".lua", ".xml", ".toc", ".ttf", ".blp", ".tga", ".png", ".cjs", ".html", ".py",
             ".otf", ".woff", ".woff2"}
    for directory in (root, HERE):
        for parent, folders, files in os.walk(directory):
            folders[:] = sorted(p for p in folders if not p.startswith(".") and
                                p not in ("build", "__pycache__", "node_modules"))
            for name in sorted(files):
                path = Path(parent) / name
                if not name.startswith(".") and path.suffix.lower() in types and path.is_file():
                    rel = path.relative_to(directory).as_posix()
                    digest.update(rel.encode() + b"\0" + hashlib.sha256(path.read_bytes()).digest())
    tocs = addon_tocs(root)
    selected = [(cl, Path(tocs[cl]["toc"]).as_posix()) for cl in clients if cl in tocs]
    digest.update(toc_digest(root, selected))
    tests = HERE.parents[1] / "tests"
    for path in [*extra, tests / "harness.lua", tests / "surface_data.lua", *sorted(tests.glob("fake_*.lua"))]:
        digest.update(hashlib.sha256(Path(path).read_bytes()).digest())
    for client in sorted(clients):
        for path in (HERE.parent / "clients" / f"{client}.json", HERE.parent / "recordings" / f"{client}-atlases.json"):
            digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


class Proof:
    live = True
    collect = Session.collect

    def __init__(self, args, expected, item, pins):
        self.args, self.expected, self.item = args, expected, item
        self.results, self.observations = {}, []
        self.clients = {key[0] for key in expected}
        self.media, self.dynamic = {}, {}
        self.extra = [item["plan"], Path(item["plan"]).with_suffix(".review.json"), item["artifact"],
                      HERE.parent / "entry_runner.lua", HERE.parent / "addon_test.lua"]
        for path in (args.hooks, args.scenarios or Path(args.addon) / "tests/scenarios.json",
                     args.faults or Path(args.addon) / "tests/faults.json"):
            if path and Path(path).is_file():
                self.extra.append(path)
        self.sources = fingerprint(args.addon, self.extra, self.clients)
        item["visual"] = dict(profile=args.visual_profile, complete=False, expected=len(expected), cases=[],
                              inputs=self.sources, pins=pins or {})

    def job(self, index, client, path, directory):
        info = dict(verify=True, client=client, path=str(Path(directory) / f"visual-{index}.jsonl"),
                    file=os.path.relpath(path, Path(self.args.addon) / "tests"))
        source = os.environ.get("CT_UI_SOURCE_" + client.upper())
        if source:
            info["source"] = source
        return info

    def observe(self, job, row, assets):
        key = job["client"], row["scenario"], row["label"]
        spec = self.expected.get(key)
        if not spec:
            raise ValueError("Unrequested visual checkpoint")
        scene = row["scene"]
        run = dict(name=row["name"], build=row["build"], client=job["client"], file=job["file"],
                   steps=[dict(label=row["label"], kind="checkpoint", time=row["time"], scene=0)], scenes=[scene])
        data = dict(format=1, live=True, runs=[run], assets={})
        if self.args.visual_profile == "synthetic":
            # Explicit fixture profile only. Never suppress missing custom fonts or artwork.
            for node in scene["nodes"]:
                if node.get("font") == "Fonts\\FRIZQT__.TTF":
                    del node["font"]
        assets.resolve(data)
        for ref, digest in assets.input_receipt().items():
            if self.media.setdefault(ref, digest) != digest:
                raise ValueError(f"Visual input changed for {ref[0]} build {ref[1]}")
        payload = dict(data=data, targetId=row["targetId"], visual=spec)
        try:
            result = subprocess.run(["node", str(HERE / "verify.cjs")], input=json.dumps(payload),
                                    text=True, capture_output=True, timeout=45)
        except subprocess.TimeoutExpired as exc:
            raise ValueError("Timed out observing the rendered checkpoint") from exc
        if result.returncode:
            raise ValueError("Browser verification failed: " + result.stderr[:450])
        observation = json.loads(result.stdout)
        crop = observation.pop("crop", None)
        if crop and self.args.out:
            with tempfile.NamedTemporaryFile(mode="wb", dir=Path(self.args.out).resolve().parent,
                                             prefix="ct-crop-", suffix=".png", delete=False) as out:
                out.write(base64.b64decode(crop, validate=True))
                observation["crop"] = Path(out.name).name
        observation.update(client=key[0], scenario=key[1], card=key[2], file=job["file"], name=row["name"],
                           targetId=row["targetId"], build=row["build"],
                           assets=sorted(data["assets"]))
        self.observations.append(observation)
        if any(check["status"] != "pass" for check in observation["checks"]):
            return {"op": "abort"}
        if "input" not in spec:
            return {"op": "resume"}
        event = observation.get("event")
        validate(event)
        if event["op"] != "click" or event["id"] != row["targetId"]:
            raise ValueError("Browser click missed the bound target")
        return event

    def run(self, command, folder, job, timeout):
        ready = Path(job["path"] + ".ready")
        args = ["luajit", *command]
        deadline = time.monotonic() + timeout
        with tempfile.TemporaryFile() as log, subprocess.Popen(
                args, cwd=folder, stdin=subprocess.PIPE, stdout=log, stderr=log) as proc:
            assets = Assets(self.args.addon, wow=self.args.wow, art=self.args.art)
            try:
                while proc.poll() is None:
                    if time.monotonic() >= deadline:
                        raise ValueError("Visual scenario timed out")
                    if not ready.exists():
                        time.sleep(.015)
                        continue
                    if ready.stat().st_size > 32 * 1024 * 1024:
                        raise ValueError("Scene exceeds 32 MiB")
                    row = json.loads(ready.read_bytes())
                    ready.unlink()
                    if "dependency" in row:
                        self.dependency(job["client"], row["dependency"])
                        reply = {"op": "resume"}
                    else:
                        reply = self.observe(job, row, assets)
                    proc.stdin.write(json.dumps(reply).encode() + b"\n")
                    proc.stdin.flush()
                log.seek(0)
                output = log.read().decode(errors="replace")
                if proc.returncode and not Path(job["path"]).exists():
                    raise ValueError("Lua capture failed: " + output[-600:])
                return subprocess.CompletedProcess(args, proc.returncode, output, "")
            finally:
                if proc.poll() is None:
                    proc.kill()
                assets.close()

    def dependency(self, client, name):
        if not isinstance(name, str) or not name or name.startswith(".") or any(c in name for c in "/\\:\0"):
            raise ValueError("Invalid load-on-demand addon name")
        key = (client, name)
        value = toc_digest(Path(self.args.addon).resolve(), [key]).hex()
        if self.dynamic.setdefault(key, value) != value:
            raise ValueError(f"Visual input changed for a load-on-demand addon on {client}")

    def check_dynamic(self):
        for key in self.dynamic:
            self.dependency(*key)

    def check_inputs(self):
        if fingerprint(self.args.addon, self.extra, self.clients) != self.sources:
            raise ValueError("Visual input changed during verification")
        self.check_dynamic()
        if self.media:
            Assets(self.args.addon, wow=self.args.wow, art=self.args.art).check_receipt(self.media)
        if self.dynamic or self.media:
            # Bind each name or file ID to its bytes without publishing private paths.
            used = sorted(json.dumps(pair) for table in (self.dynamic, self.media) for pair in table.items())
            identity = self.sources + "\n".join(used)
            self.item["visual"]["inputs"] = hashlib.sha256(identity.encode()).hexdigest()

    def finish(self):
        self.check_inputs()
        runs = [r for i in sorted(self.results) for r in self.results[i]]
        cases = reconcile(self.expected, self.observations, runs)
        self.item["visual"].update(complete=all(c["status"] == "pass" for c in cases), cases=cases)
        return cases
