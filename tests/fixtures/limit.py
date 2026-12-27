"""limit.py SECONDS COMMAND ...: runs the command and ends it with every process it started after SECONDS (exit code 124)."""
import os, signal, subprocess, sys

p = subprocess.Popen(sys.argv[2:], start_new_session=True)
try:
    sys.exit(p.wait(float(sys.argv[1])))
except subprocess.TimeoutExpired:
    os.killpg(p.pid, signal.SIGKILL)
    sys.exit(124)
