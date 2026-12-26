"""Test the portable kit in a throwaway checkout."""
import hashlib
import shutil
import subprocess
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAME = "init-kit.tar.gz"


class PortableKit(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name) / "trusted checkout"
        self.dist = self.root / "dist"
        self.files = {"init.sh", "README.md", "LICENSE", "mise.toml",
                      "assets/logo.svg", "dotfiles/zshrc", "dotfiles/activate", "scripts/package.py"}
        for pattern in ("scripts/*.sh", "scripts/lib/*.sh", "tests/test_*.py"):
            self.files.update(str(p.relative_to(ROOT)) for p in ROOT.glob(pattern))
        for name in self.files:
            dest = self.root / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, dest)

    def package(self, success=True):
        result = subprocess.run([sys.executable, str(self.root / "scripts/package.py")],
                                cwd=self.root.parent, capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode == 0, success, result.stderr)

    def test_reproducible_kit_only_contains_known_sources(self):
        (self.root / "scripts/lib/local.sh").write_text("private")
        (self.root / "dotfiles/.env").write_text("private")
        self.package()
        archive = self.dist / NAME
        data = archive.read_bytes()
        (self.root / "init.sh").touch()
        self.package()
        self.assertEqual(archive.read_bytes(), data)
        digest = hashlib.sha256(data).hexdigest()
        self.assertEqual((self.dist / (NAME + ".sha256")).read_bytes(), f"{digest}  {NAME}\n".encode())
        with tarfile.open(archive) as kit:
            self.assertCountEqual(kit.getnames(), self.files)
            for member in kit:
                self.assertTrue(member.isfile())
                self.assertEqual(kit.extractfile(member).read(), (self.root / member.name).read_bytes())
                if member.name in ("init.sh", "scripts/doctor.sh", "scripts/install-miniforge.sh"):
                    self.assertEqual(member.mode, 0o755)

    def test_reject_links_and_preserve_previous_package(self):
        self.package()
        archive = self.dist / NAME
        data = archive.read_bytes()
        lib = self.root / "scripts/lib"
        lib.rename(self.root / "original")
        lib.symlink_to(self.root / "original")
        self.package(success=False)
        self.assertEqual(archive.read_bytes(), data)
        lib.unlink()
        (self.root / "original").rename(lib)
        self.dist.rename(self.root / "artifacts")
        self.dist.symlink_to(self.root / "artifacts")
        self.package(success=False)
