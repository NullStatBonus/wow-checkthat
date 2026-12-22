"""A single local browser session with a paused Lua test. The browser never supplies code or paths."""
import copy
import hashlib
import http.server
import json
import math
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile
import time

from .session import page

BRIDGE = """<script>
let ctSequence=__CT_SEQUENCE__;
window.ctSend=async event=>{
 const response=await fetch(location.pathname,{method:"POST",
  headers:{"Content-Type":"application/json","X-CheckThat":"input"},body:JSON.stringify({sequence:ctSequence,event})})
 const result=await response.json()
 if(!response.ok)throw Error(result.error)
 ctSequence++
 return result
}
</script>"""

MAX_RECORD = 1024 * 1024
MAX_EVENTS = 4096

FIELDS = {
    "advance": "seconds", "resume": "", "leave": "id", "key": "id key", "type": "id text",
    "scroll": "id x y delta", "hover": "id x y", "click": "id x y button",
    "drag": "id x y button dx dy",
}


def validate(event):
    op = event.get("op") if isinstance(event, dict) else None
    if not isinstance(op, str) or op not in FIELDS or set(event) != {"op", *FIELDS[op].split()}:
        raise ValueError("Invalid visual input")
    for key, val in event.items():
        if key in ("op", "text", "key", "button"):
            if not isinstance(val, str) or not 0 < len(val) <= 512 or "\0" in val:
                raise ValueError("Invalid input string")
            val.encode("utf8")
        elif type(val) not in (float, int) or not -2**31 < val < 2**31 or not math.isfinite(val):
            raise ValueError("Invalid input number")
    if event.get("button", "LeftButton") not in ("LeftButton", "RightButton"):
        raise ValueError("Invalid mouse button")
    if type(event.get("id", 0)) is not int or not 0 <= event.get("seconds", 0) <= 60:
        raise ValueError("Invalid widget or clock step")


def scene_hash(scene):
    encoded = json.dumps(scene, sort_keys=True, separators=(",", ":"), ensure_ascii=True, allow_nan=False)
    return hashlib.sha256(encoded.encode("ascii")).hexdigest()


def bounded_json(path, limit):
    with path.open("rb") as stream:
        data = stream.read(limit + 1)
    if len(data) > limit:
        raise ValueError("Visual input file exceeds size limit")
    try:
        return parse_json(data)
    except RecursionError as exc:
        raise ValueError("Visual input file is nested too deeply") from exc


def parse_json(data):
    def unique(pairs):
        value = {}
        for key, item in pairs:
            if key in value:
                raise ValueError("Duplicate visual input key")
            value[key] = item
        return value
    return json.loads(data, object_pairs_hook=unique)


def checkpoint(job, row):
    # The stream has already flushed the paused checkpoint before Lua writes ready.
    sequence, occurrence = -1, 0
    with Path(job["path"]).open("rb") as stream:
        for line in stream:
            entry = parse_json(line)
            if "name" in entry:
                if entry["name"] != row["name"] or entry["build"] != row["build"]:
                    raise ValueError("Checkpoint test or build changed")
                sequence, occurrence = -1, 0
            else:
                sequence += 1
                if entry.get("kind") == "checkpoint" and entry.get("label") == row["label"]:
                    occurrence += 1
    if sequence < 0 or occurrence < 1 or row["label"] != job["pause"]:
        raise ValueError("Unmatched live checkpoint")
    return dict(format=2, client=job["client"], build=row["build"],
                name=row["name"], file=job["file"], label=row["label"],
                occurrence=occurrence, checkpoint=sequence)


def serve(initial, act):
    token = "/" + secrets.token_urlsafe(32)

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass  # Keep the session URL private.

        def setup(self):
            super().setup()
            self.connection.settimeout(5)

        def reply(self, status, data):
            html = isinstance(data, str)
            body = (data if html else json.dumps(data, separators=(",", ":"))).encode()
            self.send_response(status)
            self.send_header("Content-Type", ("text/html" if html else "application/json") + "; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            self.wfile.write(body)

        def allowed(self):
            return self.path == token and self.headers.get("Host") == host

        def do_GET(self):
            if not self.allowed():
                return self.reply(404, {"error": "Not found"})
            self.reply(200, page(server.current, BRIDGE.replace("__CT_SEQUENCE__", str(server.sequence))))

        def do_POST(self):
            if (not self.allowed() or self.headers.get("Origin") != origin
                    or self.headers.get("X-CheckThat") != "input"
                    or self.headers.get_content_type() != "application/json"):
                return self.reply(403, {"error": "Invalid session"})
            try:
                length = int(self.headers.get("Content-Length", "0"))
                if not 0 < length <= 8192:
                    raise ValueError("Invalid event length")
                request = parse_json(self.rfile.read(length))
                if not isinstance(request, dict) or set(request) != {"event", "sequence"}:
                    raise ValueError("Missing visual session sequence")
                if type(request["sequence"]) is not int:
                    raise ValueError("Invalid visual session sequence")
                event = request["event"]
                validate(event)
            except (ValueError, RecursionError):
                return self.reply(400, {"error": "Invalid visual input"})
            if request["sequence"] != server.sequence:
                return self.reply(409, {"error": "Stale visual session"})
            try:
                value = act(event)
            except (ValueError, OSError) as exc:
                server.failure = exc
                return self.reply(500, {"error": "Test disconnected"})
            if "error" in value:
                return self.reply(409, value)
            server.current = value
            server.sequence += 1
            self.reply(200, value)

    with http.server.HTTPServer(("127.0.0.1", 0), Handler) as server:
        host = "127.0.0.1:%s" % server.server_port
        origin = "http://" + host
        server.current, server.failure, server.sequence = initial, None, 0
        server.timeout = 1
        print("CheckThat live:", origin + token, file=sys.stderr, flush=True)
        deadline = time.monotonic() + 1800
        while not server.current.get("done"):
            server.handle_request()
            if server.failure:
                raise server.failure
            if time.monotonic() > deadline:
                raise ValueError("Live session expired after 30 minutes")


def drive(session, command, folder, job, timeout):
    # Separate the input channel from arbitrary addon prints. Lua publishes one
    # atomic response file per command, and blocks on stdin only at a checkpoint.
    ready = Path(job["path"] + ".ready")
    if ready.exists():
        raise ValueError("Stale visual checkpoint")
    events = []
    event_bytes = 0
    record = None
    if session.args.replay_input:
        record = bounded_json(Path(session.args.replay_input), MAX_RECORD)
    args = ["luajit", *command]
    with tempfile.TemporaryFile() as log, subprocess.Popen(
            args, cwd=folder, stdin=subprocess.PIPE, stdout=log, stderr=log) as proc:
        def receive():
            deadline = time.monotonic() + timeout
            while not ready.exists():
                if proc.poll() is not None:
                    return None
                if time.monotonic() > deadline:
                    raise ValueError("Timed out waiting for visual checkpoint")
                time.sleep(0.015)
            state = bounded_json(ready, 64 * 1024 * 1024)
            ready.unlink()
            return state

        def scene(row):
            step = dict(label=row["label"], kind="live", time=row["time"], scene=0)
            run = dict(name=row["name"], build=row["build"], client=job["client"],
                       file=job["file"], steps=[step], scenes=[copy.deepcopy(row["scene"])])
            return session.data([run], live=True)

        def act(event):
            nonlocal current, rendered, event_bytes
            binding = dict(event, sequence=len(events), sceneHash=scene_hash(rendered["runs"][0]["scenes"][0]))
            size = len(json.dumps(binding, separators=(",", ":"))) + 1
            if len(events) >= MAX_EVENTS or record_overhead + event_bytes + size > MAX_RECORD:
                raise ValueError("Visual recording limit exceeded")
            proc.stdin.write(json.dumps(event).encode() + b"\n")
            proc.stdin.flush()
            if event["op"] == "resume":
                events.append(binding)
                event_bytes += size
                return {"done": True}
            state = receive()
            if not state:
                raise ValueError("Lua stopped during live input")
            if state.get("fatal"):
                raise ValueError("Live dispatch failed: " + state["error"])
            if state.get("error"):
                return {"error": state["error"]}
            if any(state.get(key) != current.get(key) for key in ("name", "build", "label")):
                raise ValueError("Live checkpoint identity changed")
            current = state
            rendered = scene(state)
            events.append(binding)
            event_bytes += size
            return rendered

        try:
            row = current = receive()
            if row:
                if session.paused:
                    raise ValueError("Multiple tests matched the same checkpoint. Narrow --name.")
                session.paused = True
                spec = checkpoint(job, row)
                record_overhead = len(json.dumps(dict(spec, events=[]), separators=(",", ":")))
                rendered = scene(row)
                if session.args.replay_input:
                    if not isinstance(record, dict) or set(record) != {*spec, "events"} or any(
                            type(record.get(k)) is not type(v) or record.get(k) != v for k, v in spec.items()):
                        raise ValueError("Recording does not match this checkpoint")
                    actions = record["events"]
                    if not isinstance(actions, list) or not 0 < len(actions) <= MAX_EVENTS:
                        raise ValueError("Incomplete or oversized recording")
                    validated = []
                    for i, binding in enumerate(actions):
                        if (not isinstance(binding, dict) or type(binding.get("sequence")) is not int
                                or binding["sequence"] != i or not isinstance(binding.get("sceneHash"), str)):
                            raise ValueError("Invalid recording sequence")
                        event = {k: v for k, v in binding.items() if k not in ("sequence", "sceneHash")}
                        validate(event)
                        if (event["op"] == "resume") != (i == len(actions) - 1):
                            raise ValueError("Incomplete or premature resume")
                        validated.append((event, binding["sceneHash"]))
                    for event, expected in validated:
                        if scene_hash(rendered["runs"][0]["scenes"][0]) != expected:
                            raise ValueError("Recording scene or target changed")
                        status = act(event)
                        if "error" in status:
                            raise ValueError("Replay rejected: " + status["error"])
                else:
                    serve(rendered, act)
                    # A later test or file can still match the same pause.
                    session.recording = dict(spec, events=events)
                if receive():
                    raise ValueError("Multiple tests matched the same checkpoint. Narrow --name.")
            log.seek(0)
            return subprocess.CompletedProcess(args, proc.returncode, log.read().decode(errors="replace"), "")
        finally:
            if proc.poll() is None:
                proc.kill()
            proc.wait()
            for path in (ready, Path(job["path"] + ".tmp")):
                path.unlink(missing_ok=True)
