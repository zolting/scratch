"""Run the standalone C0 worker against generated books, including process startup."""
import argparse
import json
import math
import os
from pathlib import Path
import selectors
import signal
import statistics
import subprocess
import sys
import tempfile
import time


def observe(proc, cancel_delay):
    """Drain diagnostics to EOF under one deadline. Reap exactly this worker."""
    deadline = time.monotonic() + 20
    diagnostics = bytearray()
    sent = None
    with selectors.DefaultSelector() as selector:
        selector.register(proc.stderr, selectors.EVENT_READ)
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not selector.select(remaining):
                raise TimeoutError(bytes(diagnostics[:256]))
            chunk = os.read(proc.stderr.fileno(), 4096)
            if not chunk:
                break
            diagnostics.extend(chunk)
            if len(diagnostics) > 65536:
                raise RuntimeError("Worker diagnostics exceeded 64 KiB")
            if cancel_delay is not None and sent is None and b"epub-probe-loaded\n" in diagnostics:
                if cancel_delay:
                    time.sleep(cancel_delay)
                sent = time.perf_counter_ns()
                try:
                    os.kill(proc.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
                deadline = time.monotonic() + 2
    while time.monotonic() < deadline:
        pid, status, usage = os.wait4(proc.pid, os.WNOHANG)
        if pid:
            proc.returncode = os.waitstatus_to_exitcode(status)
            if not diagnostics.startswith(b"epub-probe-ready\n"):
                raise RuntimeError(bytes(diagnostics[:256]))
            return usage, sent
        time.sleep(0.0001)
    raise TimeoutError("Worker did not exit")


def measure(binary, path, cancel_delay=None, eager=False):
    with tempfile.TemporaryFile() as output:
        start = time.perf_counter_ns()
        cmd = [binary, "--epub-probe", path] + (["--eager"] if eager else [])
        with subprocess.Popen(cmd, stdout=output,
                              stderr=subprocess.PIPE, bufsize=0) as proc:
            try:
                usage, sent = observe(proc, cancel_delay)
                finish = time.perf_counter_ns()
            finally:
                if proc.returncode is None:
                    proc.kill()
                    proc.wait()
        if sent is not None and proc.returncode == -signal.SIGTERM:
            return (finish - sent) / 1e6
        output.seek(0)
        result = json.load(output)
        if proc.returncode or result["status"] != "ok" or (path != "--baseline" and not result["text_bytes"]):
            raise RuntimeError(result)
        if cancel_delay is not None:
            return None  # Finished before termination. Never count this as a cancellation.
        result["rss_mib"] = usage.ru_maxrss / (1048576 if sys.platform == "darwin" else 1024)
        result["first_extracted_ms"] = result["first_text_ns"] / 1e6
        result["total_wall_ms"] = (finish - start) / 1e6
        return result


def stats(values):
    return dict(median=statistics.median(values),
                p95=sorted(values)[math.ceil(.95 * len(values)) - 1], maximum=max(values))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, default=Path("scratch"))
    parser.add_argument("--runs", type=int, default=30)
    parser.add_argument("--eager", action="store_true")
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    binary = args.binary.resolve()
    idle = stats([measure(binary, "--baseline")["rss_mib"] for _ in range(args.runs)])
    print(json.dumps(dict(case="baseline", runs=args.runs, rss_mib=idle)), flush=True)
    with tempfile.TemporaryDirectory() as root:
        for case in ("river2", "river3", "long", "single", "technical"):
            path = Path(root) / (case + ".epub")
            # Keep generator allocations out of the launcher's high-water mark.
            subprocess.run([sys.executable, "-B", str(Path(__file__).with_name("epub_fixtures.py")),
                            path, case], check=True)
            runs = [measure(binary, path, eager=args.eager) for _ in range(args.runs)]
            report = {key: stats([r[key] for r in runs])
                      for key in ("rss_mib", "first_extracted_ms", "total_wall_ms")}
            if case in ("technical", "single"):
                attempts = [measure(binary, path, (i % 3) * .00025, args.eager) for i in range(args.runs)]
                completed = [ms for ms in attempts if ms is not None]
                report["finished_before_cancel"] = len(attempts) - len(completed)
                report["cancel_ms"] = stats(completed) if completed else None
            print(json.dumps(dict(case=case, eager=args.eager, size=path.stat().st_size, runs=len(runs),
                                  example=runs[0], **report)), flush=True)


if __name__ == "__main__":
    main()
