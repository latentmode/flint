"""Isolated macOS-only evaluator used for both Flint checkpoints."""
import ctypes
import json
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent


if sys.platform == "darwin":
    _rusage = ctypes.CDLL("/usr/lib/libproc.dylib").proc_pid_rusage
    _rusage.argtypes = (ctypes.c_int, ctypes.c_int, ctypes.c_void_p)


def grade(payload):
    command = [sys.executable, "-I", "-S", "-B", str(HERE / "worker.py")]
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                          text=True, env={"PATH": "/usr/bin", "LC_ALL": "C"}, cwd="/", close_fds=True) as child:
        # Bound resident memory from the parent even for extension-module allocations.
        # Darwin rusage_info_v0 contains ri_resident_size after a UUID and six uint64 values.
        rusage = (ctypes.c_uint64 * 12)()
        deadline = time.monotonic() + 6
        child.stdin.write(json.dumps(payload))
        child.stdin.close()
        while child.poll() is None:
            status = _rusage(child.pid, 0, ctypes.byref(rusage))
            # Offset 16 bytes UUID + 6 uint64 fields (user/system/wakeups/interrupts/pageins/wired).
            exceeded = status == 0 and rusage[8] > 512 * 1024**2
            if exceeded or time.monotonic() > deadline:
                child.kill()
                child.wait()
                return {"passed": False, "reason": "memory-limit" if exceeded else "wall-timeout"}
            time.sleep(0.025)
        result = child.stdout.read(4096).strip()
        if not result:
            return {"passed": False, "reason": f"worker exit {child.returncode} without score"}
        return json.loads(result)


def preflight():
    r = grade({"preflight": True, "solution": "from typing import List\nimport math\ndef f(a: List): return math.prod(a)",
               "entry_point": "f", "tests": "def check(f): assert f([2,3])==6"})
    if r != {"passed": True}:
        raise RuntimeError(f"OS sandbox preflight failed: {r}")
