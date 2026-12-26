"""Build an init kit from a trusted working tree. No server-side Python required."""
import gzip
import hashlib
import io
import tarfile
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
NAME = "init-kit.tar.gz"
EXECUTABLES = ("init.sh", "scripts/doctor.sh", "scripts/install-miniforge.sh")
SOURCES = EXECUTABLES + (
    "LICENSE", "README.md", "assets/logo.svg", "mise.toml",
    "dotfiles/activate", "dotfiles/zshrc",
    "scripts/lib/cli.sh", "scripts/lib/conda.sh", "scripts/lib/download.sh",
    "scripts/lib/host.sh", "scripts/lib/shell.sh", "scripts/lib/tools.sh",
    "scripts/package.py", "tests/test_init.py", "tests/test_package.py",
)


def build(archive):
    # Omit creator, timestamps, local permissions and the temporary filename.
    with archive.open("wb") as output, gzip.GzipFile(
        filename="", mode="wb", fileobj=output, mtime=0, compresslevel=9
    ) as stream, tarfile.open(fileobj=stream, mode="w|", format=tarfile.USTAR_FORMAT) as kit:
        for name in SOURCES:
            source = ROOT / name
            if not source.is_file() or source.resolve() != source:
                raise SystemExit(f"Missing or linked source: {name}")
            data = source.read_bytes()
            entry = tarfile.TarInfo(name)
            entry.mode = 0o755 if name in EXECUTABLES else 0o644
            entry.size = len(data)
            kit.addfile(entry, io.BytesIO(data))


def main():
    if DIST.is_symlink():
        raise SystemExit("Refusing to write through a dist symlink")
    DIST.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=DIST) as temp:
        archive = Path(temp) / NAME
        checksum = Path(temp) / (NAME + ".sha256")
        build(archive)
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        checksum.write_bytes(f"{digest}  {NAME}\n".encode("ascii"))
        archive.replace(DIST / NAME)
        checksum.replace(DIST / checksum.name)
    print(f"{digest}  dist/{NAME}")


if __name__ == "__main__":
    main()
