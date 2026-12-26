"""Offline medians on a clean account. Network latency is outside these budgets."""
import os
import shutil
import statistics
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def measure(home, *options):
    runs = []
    for _ in range(7):
        start = time.perf_counter()
        subprocess.run(["/bin/bash", str(ROOT / "init.sh"), *options],
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, cwd=home,
                       env={"HOME": home, "PATH": "/usr/bin:/bin"}, check=True, timeout=10)
        runs.append((time.perf_counter() - start) * 1000)
    return statistics.median(runs)


def main():
    if shutil.which("git", path="/usr/bin:/bin") is None:
        raise SystemExit("Benchmark requires a host Git executable")
    with tempfile.TemporaryDirectory() as home:
        # Use a real, already-present Git binary for the no-op install path.
        subprocess.run(["/bin/bash", str(ROOT / "init.sh"), "--only", "git", "--yes"],
                       env={"HOME": home, "PATH": "/usr/bin:/bin"}, cwd=home, check=True)
        cases = [
            ("CLI startup", ("--list",), 250),
            ("Full preview", ("--profile", "full", "--dry-run"), 400),
            ("Repeat install", ("--only", "git", "--yes"), 500),
        ]
        results = [(label, measure(home, *args), limit) for label, args, limit in cases]
    lines = ["| Operation | Median (7 runs) | Budget |", "|---|---:|---:|"]
    lines += [f"| {label} | {ms:.1f} ms | {limit} ms |" for label, ms, limit in results]
    table = "\n".join(lines) + "\n"
    print(table)
    if os.getenv("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(table)
    if any(ms > limit for _, ms, limit in results):
        raise SystemExit("Installer exceeded the offline latency budget")


if __name__ == "__main__":
    main()
