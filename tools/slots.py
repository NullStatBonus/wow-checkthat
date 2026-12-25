#!/usr/bin/env python3
"""Share this computer between test runs. Every test process holds one slot, and all runs of one user share the same slots.

  python3 tools/slots.py status                 show the limit, free memory, load and who holds a slot (ct slots)
  python3 tools/slots.py exec OUT COMMAND ...   wait for a slot, then become COMMAND with its output in OUT (tests/run.lua)

The limit comes from the machine: half the CPUs, or one slot for each 2 GB of memory when that is fewer. Before a test process
starts, the memory that stays free and the load are checked too. One slot ignores that check, so a busy machine is slow and
never stuck. A running test is never stopped. A slot is a file lock: the system frees it when its process ends.

CT_SLOTS=N sets the limit. CT_SLOTS=off turns slots off, which is the default when CI is set. Standard library only.
"""
import errno, contextlib, json, os, random, sys, threading, time

GB = 1024 ** 3
KEEP_FREE = 0.35  # share of memory that stays free after a test process takes its part
PER_SLOT = GB     # a level 9 test file with its fork peaks near this
MAX_LOAD = 0.8    # share of the CPUs
NICE = 10
HELD = "CT_SLOT_HELD"      # the lock file of the slot this process runs in
NOTICE = "CT_SLOT_NOTICE"  # a file whose time says when this run last printed that it waits
STOP = threading.Event()   # set on Ctrl-C: nothing that waits may start
_noticed = [0.0]


def cpus():
    try:
        return len(os.sched_getaffinity(0)) or 1
    except (AttributeError, OSError):
        return os.cpu_count() or 1


def _sysctl(name, size):
    import ctypes
    value, length = ctypes.c_uint64(0), ctypes.c_size_t(size)
    if ctypes.CDLL(None).sysctlbyname(name.encode(), ctypes.byref(value), ctypes.byref(length), None, 0):
        raise OSError(name)
    return value.value


def memory():
    """(total bytes, free bytes, under pressure). (None, None, False) when the system does not say."""
    try:
        if sys.platform == "darwin":
            total = _sysctl("hw.memsize", 8)
            return total, total * _sysctl("kern.memorystatus_level", 4) // 100, _sysctl("kern.memorystatus_vm_pressure_level", 4) > 1
        if os.name == "nt":
            import ctypes
            class Status(ctypes.Structure):
                _fields_ = [("size", ctypes.c_ulong), ("used", ctypes.c_ulong)] + [
                    (n, ctypes.c_ulonglong) for n in ("total", "free", "pageTotal", "pageFree", "virtTotal", "virtFree", "extended")]
            s = Status(size=ctypes.sizeof(Status))
            if not ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(s)):
                return None, None, False
            return s.total, s.free, False
        with open("/proc/meminfo") as f:
            info = {k: int(v.split()[0]) * 1024 for k, v in (line.split(":", 1) for line in f)}
        # WSL1 has no MemAvailable.
        free = info["MemAvailable"] if "MemAvailable" in info else info["MemFree"] + info.get("Cached", 0) + info.get("Buffers", 0)
        return info["MemTotal"], free, False
    except (OSError, AttributeError, KeyError, ValueError):
        return None, None, False


def load():
    try:
        return os.getloadavg()[0]
    except (AttributeError, OSError):
        return None


def setting():
    """None: calculate the limit. 0: slots are off. A number: the limit."""
    value = os.environ.get("CT_SLOTS", "").strip().lower()
    if value in ("off", "0"):
        return 0
    if value:
        if not value.isdecimal():
            raise ValueError("CT_SLOTS needs a number of 1 or more, or off")
        return int(value)
    return 0 if os.environ.get("CI") else None


def limit():
    fixed = setting()
    if fixed:
        return fixed
    total = memory()[0]
    return max(1, min(cpus() // 2, total // (2 * GB) if total else cpus()))


def busy():
    """Why no further test process may start now, or None."""
    total, free, pressure = memory()
    if pressure:
        return "the system is low on memory"
    if total and free - PER_SLOT < KEEP_FREE * total:
        return "%.1f of %.0f GB memory is free" % (free / GB, total / GB)
    now = load()
    if now is not None and now > MAX_LOAD * cpus():
        return "the load is %.1f on %d CPUs" % (now, cpus())
    return None


def cache():
    """The folder for files the tools can make again. It sits outside every install, so an update keeps it."""
    if os.name == "nt":
        base = os.environ.get("LOCALAPPDATA") or os.path.join(os.path.expanduser("~"), "AppData", "Local")
    else:
        base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    return os.path.join(base, "checkthat")


def folder():
    return os.environ.get("CT_SLOT_DIR") or os.path.join(cache(), "slots")


def _lock(path, strict=False):
    """An open file descriptor that holds the lock, or None when another process has it. strict: raise when the file system cannot lock."""
    fd = os.open(path, os.O_RDWR | os.O_CREAT, 0o600)
    try:
        if os.name == "nt":
            import msvcrt
            os.lseek(fd, 1 << 20, os.SEEK_SET)  # past the text, which stays readable
            msvcrt.locking(fd, msvcrt.LK_NBLCK, 1)
            os.lseek(fd, 0, os.SEEK_SET)
        else:
            import fcntl
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return fd
    except OSError as e:
        os.close(fd)
        if strict and e.errno not in (errno.EACCES, errno.EAGAIN, errno.EWOULDBLOCK, errno.EDEADLK):
            raise
        return None


def _take():
    """(fd, path, None) or (None, None, why not)."""
    parent = os.environ.get(HELD)
    if parent:  # a run inside a slot uses that slot for one process, so it can always go on
        fd = _lock(parent + ".child")
        if fd is not None:
            return fd, parent + ".child", None
    count, why = limit(), None
    for i in range(count):
        if i == 1:
            why = busy()
            if why:
                return None, None, why
        path = os.path.join(folder(), "slot-%d" % i)
        fd = _lock(path)
        if fd is not None:
            return fd, path, None
    return None, None, "%d of %d test slots are in use" % (count, count)


def _notice(why):
    if os.environ.get(HELD):
        return
    now, path = time.time(), os.environ.get(NOTICE)
    try:
        last = os.path.getmtime(path) if path and os.path.exists(path) else 0.0 if path else _noticed[0]
        if now - last < 60:
            return
        if path:
            with open(path, "w"):
                pass
    except OSError:
        return
    _noticed[0] = now
    print("waiting to start more tests: %s (ct slots shows them)" % why, file=sys.stderr, flush=True)


def acquire(what=""):
    """Wait for a slot: (fd, path). (None, None) when slots are off or their folder cannot be written."""
    if setting() == 0:
        return None, None
    try:
        os.makedirs(folder(), exist_ok=True)
        if hasattr(os, "getpriority"):
            os.nice(max(0, NICE - os.getpriority(os.PRIO_PROCESS, 0)))
    except OSError:
        return None, None
    began, pause = time.monotonic(), 0.1
    while True:
        if STOP.is_set() or not threading.main_thread().is_alive():  # Ctrl-C ended the run
            raise KeyboardInterrupt
        try:
            fd, path, why = _take()
        except OSError:
            return None, None
        if fd is not None:
            text = json.dumps({"pid": os.getpid(), "folder": os.getcwd(), "what": what})
            os.ftruncate(fd, 0)
            os.write(fd, text.encode())
            return fd, path
        if time.monotonic() - began > 3:
            _notice(why)
        time.sleep(pause * random.uniform(0.7, 1.3))
        pause = min(1.0, pause * 1.5)


@contextlib.contextmanager
def slot(what=""):
    """Hold a slot. Yields the variables a child process needs to run inside it ({} when slots are off)."""
    fd, path = acquire(what)
    try:
        yield {HELD: path} if path else {}
    finally:
        if fd is not None:
            os.close(fd)


def status():
    total, free, _ = memory()
    now, off = load(), setting() == 0
    lines = ["Test slots: off" if off else "Test slots: %d for all runs together" % limit()]
    lines.append("This computer: %d CPUs%s%s" % (cpus(), ", %.1f of %.0f GB memory free" % (free / GB, total / GB) if total else "",
                                                 ", load %.1f" % now if now is not None else ""))
    if not off:
        why = busy()
        lines.append("More tests can start: " + ("only one at a time, because " + why if why else "yes, while a slot is free"))
        held = 0
        for name in sorted(os.listdir(folder())) if os.path.isdir(folder()) else []:
            if not name.startswith("slot-") or name.endswith(".child"):
                continue
            path = os.path.join(folder(), name)
            fd = _lock(path)
            if fd is not None:
                os.close(fd)
                continue
            held += 1
            try:
                with open(path) as f:
                    who = json.load(f)
                lines.append("  %s: process %s, %s, in %s" % (name, who["pid"], who["what"] or "tests", who["folder"]))
            except (OSError, ValueError, KeyError):
                lines.append("  %s: in use" % name)
        lines.append("In use: %d" % held)
    return "\n".join(lines)


def main(argv):
    if argv[:1] == ["exec"] and len(argv) > 2:
        fd, path = acquire(" ".join(a for a in argv[3:] if a.endswith(".lua")))
        if fd is not None:
            os.set_inheritable(fd, True)  # the command keeps the lock until it ends
            os.environ[HELD] = path
        out = os.open(argv[1], os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        if os.name == "nt":  # execvp ends this process there, which would free the slot too early
            import subprocess
            return subprocess.call(argv[2:], stdout=out, stderr=out)
        os.dup2(out, 1)
        os.dup2(out, 2)
        os.execvp(argv[2], argv[2:])
    if argv == ["status"]:
        print(status())
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except ValueError as e:
        print("error:", e, file=sys.stderr)
        sys.exit(2)
