"""Build twice, verify the archive against the checkout, then exercise its entry point."""
import hashlib
import os
import runpy
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILDER = ROOT / "scripts/package.py"
ARCHIVE = ROOT / "dist/init-kit.tar.gz"


def verify():
    manifest = runpy.run_path(str(BUILDER))
    digest = hashlib.sha256(ARCHIVE.read_bytes()).hexdigest()
    expected = f"{digest}  {ARCHIVE.name}\n".encode("ascii")
    if ARCHIVE.with_suffix(".gz.sha256").read_bytes() != expected:
        raise SystemExit("Kit checksum mismatch")
    with tarfile.open(ARCHIVE) as kit:
        if sorted(kit.getnames()) != sorted(manifest["SOURCES"]):
            raise SystemExit("Unexpected, duplicate or missing archive entry")
        for member in kit:
            mode = 0o755 if member.name in manifest["EXECUTABLES"] else 0o644
            if not member.isfile() or member.mode != mode:
                raise SystemExit(f"Invalid archive member: {member.name}")
            data = kit.extractfile(member).read()
            if data != (ROOT / member.name).read_bytes() or b"\r\n" in data:
                raise SystemExit(f"Unexpected content or line endings: {member.name}")
    print(f"Verified {len(manifest['SOURCES'])} files, sha256={digest}")


def main():
    subprocess.run([sys.executable, str(BUILDER)], check=True)
    first = ARCHIVE.read_bytes()
    subprocess.run([sys.executable, str(BUILDER)], check=True)
    if first != ARCHIVE.read_bytes():
        raise SystemExit("Two consecutive builds produced different bytes")
    verify()
    if os.name != "nt":
        with tempfile.TemporaryDirectory() as folder:
            home = Path(folder) / "empty-home"
            home.mkdir()
            subprocess.run(["tar", "-xzf", str(ARCHIVE), "-C", folder], check=True)
            subprocess.run(["./init.sh", "--profile", "runtime", "--dry-run"], cwd=folder,
                           env={"HOME": str(home), "PATH": "/usr/bin:/bin"}, check=True)
            if any(home.iterdir()):
                raise SystemExit("Preview modified HOME")


if __name__ == "__main__":
    main()
