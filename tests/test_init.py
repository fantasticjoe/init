"""Offline black-box checks. Never inherits the caller's HOME or PATH."""
import os
import pty
import select
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASH = os.environ.get("TEST_BASH", "/bin/bash")
# In disposable root CI containers, permit writes only to our temporary HOME.
ROOT_FLAGS = ["--allow-root"] if os.geteuid() == 0 else []


class Bootstrap(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.tmp = Path(work.name)
        self.home = self.tmp / "home"
        self.home.mkdir()
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        self.log = self.tmp / "events"
        self.log.touch()
        self.env = dict(HOME=str(self.home), PATH=str(self.bin), LOG=str(self.log),
                        TMPDIR=str(self.tmp), LC_ALL="C", TERM="dumb")
        for name in ("bash sh dirname cat grep sed awk tr cut mktemp mkdir rmdir rm "
                     "ln mv cp chmod tar gzip xz shasum sha256sum readlink cmp "
                     "git env head tail uname sort sleep touch").split():
            if shutil.which(name):
                (self.bin / name).symlink_to(shutil.which(name))
        for name in ("curl", "sudo", "apt-get", "dnf", "pacman", "mise", "zsh"):
            self.stub(name, 'echo "unexpected: $0 $*" >> "$LOG"; exit 77')

    def stub(self, name, body):
        path = self.bin / name
        if path.is_symlink():
            path.unlink()
        path.write_text("#!/bin/bash\nset -eu\n" + body + "\n")
        path.chmod(0o755)

    def invoke(self, *args, status=0, script="init.sh"):
        p = subprocess.run([BASH, str(ROOT / script), *ROOT_FLAGS, *args], env=self.env,
                           cwd=self.tmp, stdin=subprocess.DEVNULL, text=True,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
        self.assertEqual(p.returncode, status, p.stdout)
        return p.stdout

    def unchanged(self):
        self.assertEqual(self.log.read_text(), "")
        self.assertEqual(list(self.home.iterdir()), [])

    def test_offline_runtime_preview_without_mise(self):
        (self.bin / "mise").unlink()
        out = self.invoke("--profile", "runtime", "--dry-run")
        self.assertIn("python@", out)
        self.assertIn("node@lts", out)
        self.assertIn("uv@", out)
        self.assertNotIn("rust@", out)
        self.assertNotIn(".zshrc", out)
        self.assertNotIn("miniforge3", out)
        self.unchanged()

    def test_composable_selection(self):
        out = self.invoke("-n", "--only", "node,python", "--only", "node")
        self.assertEqual(out.count("node@"), 1)
        self.assertIn("python@3.13", out)
        self.assertNotIn("uv@", out)
        out = self.invoke("-n", "-p", "dev", "--skip", "rust,go", "--jobs", "2")
        self.assertIn("ripgrep@", out)
        self.assertNotIn("rust@", out)
        self.assertIn("jobs=2", out)
        self.assertIn(".zshrc", self.invoke("-n", "-p", "shell"))
        self.assertIn("miniforge3", self.invoke("-n", "--only", "task"))
        self.unchanged()

    def test_invalid_input_and_noninteractive_guard(self):
        for args in (["--only", "node;echo bad"], ["--only", "nope"],
                     ["--only", "node,,python"], ["--profile", "xyz"],
                     ["--jobs", "0"], ["--jobs", "9999"], ["--profile"],
                     ["--only", "node", "--skip", "node"],
                     ["--profile", "full", "--only", "node"],
                     ["--sudo", "--no-sudo"], ["--yes", "--doctor"],
                     ["--force-dotfiles"]):
            self.invoke(*args, status=2)
        self.assertIn("--yes", self.invoke("--only", "node", status=2))
        self.assertIn("runtime", self.invoke("--help"))
        self.assertIn("go", self.invoke("--list"))
        self.unchanged()

    def test_packages_are_opt_in_and_never_run_in_preview(self):
        self.stub("uname", 'if [[ $1 == -s ]]; then echo Linux; else echo x86_64; fi')
        (self.bin / "zsh").unlink()
        out = self.invoke("--only", "packages", "--yes", status=1)
        self.assertIn("--sudo", out)
        self.assertIn("zsh", out)
        self.unchanged()
        out = self.invoke("--only", "packages", "-n", "--sudo")
        self.assertIn("zsh", out)
        self.unchanged()

    def test_complete_packages_and_concurrency(self):
        self.assertIn("Ready", self.invoke("--only", "packages", "--yes"))
        self.unchanged()
        lock = self.home / ".init.lock"
        lock.mkdir()
        self.assertIn(".init.lock", self.invoke("--only", "packages", "-y", status=1))
        self.assertTrue(lock.is_dir())

    def test_unsupported_host_fails_before_changes(self):
        self.stub("uname", 'echo unsupported')
        self.assertIn("Unsupported", self.invoke("-y", "--only", "node", status=1))
        self.unchanged()

    def test_invalid_home_fails_before_changes(self):
        self.env["HOME"] = "/"
        self.assertIn("HOME", self.invoke("-y", status=1))
        self.unchanged()

    def test_unsupported_platforms_stop_before_home_or_downloads(self):
        self.stub("uname", 'if [[ $1 == -s ]]; then echo MINGW64_NT; else echo x86_64; fi')
        self.env["HOME"] = r"C:\Users\demo"
        self.assertIn("Unsupported host", self.invoke("--only", "mise", "-y", status=1))
        self.env["HOME"] = str(self.home)
        self.stub("uname", 'if [[ $1 == -s ]]; then echo Linux; else echo aarch64; fi')
        self.stub("ldd", 'echo "musl libc (aarch64)" >&2; exit 1')
        self.assertIn("glibc", self.invoke("--only", "mise", "-y", status=1))
        self.unchanged()

    def test_two_processes_and_interrupted_download_allow_retry(self):
        (self.bin / "mise").unlink()
        self.stub("curl", r'''
while [[ $1 != -o ]]; do shift; done
printf partial > "$2"
touch "$TMPDIR/started"
while [[ ! -e $TMPDIR/finish ]]; do sleep 0.1; done
exit 18''')
        args = [*ROOT_FLAGS, "--only", "mise", "--yes"]
        with subprocess.Popen([BASH, str(ROOT / "init.sh"), *args], cwd=self.tmp, env=self.env,
                              stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True) as first:
            try:
                deadline = time.monotonic() + 15
                while not (self.tmp / "started").exists() and first.poll() is None:
                    self.assertLess(time.monotonic(), deadline)
                    time.sleep(0.05)
                self.assertTrue((self.tmp / "started").exists())
                self.assertIn(".init.lock", self.invoke("--only", "mise", "--yes", status=1))
                self.assertTrue((self.home / ".init.lock").is_dir())
            finally:
                (self.tmp / "finish").touch()
                output = first.communicate(timeout=15)[0]
        self.assertEqual(first.returncode, 18, output)
        self.unchanged()
        self.stub("mise", '[[ $1 == --version ]]')
        self.invoke("--only", "mise", "--yes")
        self.unchanged()

    def test_missing_mise_checks_integrity_before_execution(self):
        (self.bin / "mise").unlink()
        self.stub("curl", r'''
echo "$*" >> "$LOG"
while [[ $1 != -o ]]; do shift; done
echo 'echo bad >> "$LOG"' > "$2"
''')
        self.assertIn("SHA-256", self.invoke("-y", "--only", "node", status=1))
        self.assertIn("https://github.com/jdx/mise/releases/download/v", self.log.read_text())
        self.assertNotIn("bad", self.log.read_text())
        self.assertFalse((self.home / ".local/bin/mise").exists())
        self.assertFalse((self.home / ".init.lock").exists())

    def test_single_batch_and_repeat(self):
        self.stub("mise", r'''
case "$1" in
  install) echo "$*" >> "$LOG"; touch "$HOME/installed" ;;
  --version) echo 2026.12.19 ;;
  ls) if [[ -e $HOME/installed ]]; then printf "node 26 config lts\nuv 0.14 config latest\n"; fi ;;
  bin-paths) if [[ -e $HOME/installed ]]; then printf "node\nuv\n"; fi ;;
  *) exit 78 ;;
esac''')
        self.home.rename(self.tmp / "test home")
        self.home = self.tmp / "test home"
        self.env["HOME"] = str(self.home)
        args = ("--only", "node,uv,node", "--jobs", "3")
        self.invoke("--yes", *args)
        self.invoke("--yes", *args)
        self.invoke("--doctor", *args)
        self.assertEqual(self.log.read_text().splitlines(), ["install --jobs 3 uv@latest node@lts"])
        files = list((self.home / ".config/mise/conf.d").glob("*.toml"))
        self.assertEqual(len(files), 2)
        self.assertFalse((self.home / ".zshrc").exists())
        (self.home / "installed").unlink()
        self.assertIn("node", self.invoke("--doctor", *args, status=1))

    def test_tool_queries_are_batched_and_skip_empty_binary_scans(self):
        self.stub("mise", r'''
echo "$1" >> "$LOG"
case "$1" in
  ls)
    echo 'python 3.13 config 3.13'
    if [[ -e $HOME/installed ]]; then echo 'node 26 config lts'; fi ;;
  bin-paths) printf 'node\npython3\n' ;;
  install) touch "$HOME/installed" ;;
esac''')
        self.invoke("--only", "node", "--yes")
        self.assertEqual(self.log.read_text().splitlines(), ["ls", "install", "ls", "bin-paths"])
        self.log.write_text("")
        self.invoke("--only", "node,python", "--yes")
        self.assertEqual(self.log.read_text().splitlines(), ["ls", "bin-paths"])

    def test_failed_install_does_not_publish_defaults(self):
        self.invoke("--only", "node", "-y", status=77)
        self.assertFalse((self.home / ".config/mise/conf.d/init-node.toml").exists())
        self.assertFalse((self.home / ".init.lock").exists())
        f = self.home / ".config/mise/conf.d/init-node.toml"
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text("keep")
        self.assertIn("init-node.toml", self.invoke("-y", "--only", "node", status=1))
        self.assertEqual(f.read_text(), "keep")

    def test_zshrc_conflict_precedes_tool_install_and_backup_is_reversible(self):
        rc = self.home / ".zshrc"
        rc.write_text("mine")
        out = self.invoke("--only", "dotfiles,node", "-y", status=1)
        self.assertIn(".zshrc", out)
        self.assertEqual(rc.read_text(), "mine")
        self.assertEqual(self.log.read_text(), "")
        self.stub("zsh", 'exit 0')
        self.invoke("--only", "dotfiles", "--backup-zshrc", "-y")
        self.invoke("--only", "dotfiles", "-y")
        self.invoke("--only", "dotfiles", "--doctor")
        self.assertTrue(rc.is_symlink())
        self.assertEqual(rc.resolve(), ROOT / "dotfiles/zshrc")
        self.assertEqual([f.read_text() for f in self.home.glob(".zshrc.before-init.*/.zshrc")], ["mine"])

    def test_dangling_or_unrelated_link_is_never_trusted(self):
        (self.home / ".zshrc").symlink_to(self.home / "nowhere")
        self.assertIn(".zshrc", self.invoke("--only", "dotfiles", "--doctor", status=1))
        self.invoke("--only", "dotfiles", "--yes", status=1)
        self.assertTrue((self.home / ".zshrc").is_symlink())
        (self.home / ".oh-my-zsh").symlink_to(self.tmp)
        self.invoke("--only", "repos", "--yes", status=1)
        self.assertFalse((self.tmp / "custom").exists())

    def test_wrong_origin_stops_before_install(self):
        dest = self.home / ".oh-my-zsh"
        subprocess.run(["git", "init", "-q", str(dest)], env=self.env, check=True)
        subprocess.run(["git", "-C", str(dest), "remote", "add", "origin",
                        "https://example.org/other.git"], env=self.env, check=True)
        self.assertIn("origin", self.invoke("--only", "repos,go", "--yes", status=1))
        self.assertEqual(self.log.read_text(), "")

    def test_missing_git_cannot_hide_checkout_conflicts(self):
        (self.bin / "git").unlink()
        self.stub("uname", 'if [[ $1 == -s ]]; then echo Linux; else echo aarch64; fi')
        dest = self.home / ".oh-my-zsh"
        dest.mkdir()
        self.assertIn("Not a Git checkout", self.invoke("--only", "repos,node", "-y", status=1))
        (dest / ".git").mkdir()
        self.assertIn("Incomplete checkout", self.invoke("--only", "repos", "-n", status=1))
        (dest / "oh-my-zsh.sh").touch()
        plugins = dest / "custom/plugins"
        plugins.mkdir(parents=True)
        (plugins / "zsh-autosuggestions").symlink_to(self.tmp)
        self.assertIn("symlink", self.invoke("--only", "repos", "-n", status=1))
        self.assertEqual(self.log.read_text(), "")

    def test_home_project_does_not_control_mise(self):
        (self.home / "mise.toml").write_text("invalid")
        self.stub("mise", 'if [[ -e mise.toml ]]; then exit 8; fi')
        self.invoke("--only", "mise", "--yes")

    def test_miniforge_preflight(self):
        prefix = self.home / "miniforge3"
        prefix.mkdir()
        self.assertIn("incomplete", self.invoke("-y", "--only", "node,conda", status=1))
        self.assertEqual(self.log.read_text(), "")
        prefix.rmdir()
        prefix.symlink_to(self.tmp)
        self.invoke("-y", "--only", "conda", status=1)
        self.assertEqual(self.log.read_text(), "")

    def test_conda_completion_and_configuration_are_isolated(self):
        prefix = self.home / "miniforge3"
        (prefix / "bin").mkdir(parents=True)
        (prefix / "etc/profile.d").mkdir(parents=True)
        (prefix / "etc/profile.d/conda.sh").touch()
        (prefix / "conda-meta").mkdir()
        (prefix / "conda-meta/conda-completion-1.json").touch()
        (self.home / ".condarc").write_text("channels: [conda-forge]")
        (self.home / ".zshrc").write_text("mine")
        self.stub("conda", r'''
case "$*" in
  "config --show auto_activate_base") echo "auto_activate: False" ;;
  *"generate --no-repodata")
    echo generate >> "$LOG"
    mkdir -p "$3"
    echo data > "$3/completion.msgpack" ;;
  *"init zsh") echo 'compdef _conda conda' ;;
  "completion --help") exit 0 ;;
  *) echo "$*" >> "$LOG"; exit 70 ;;
esac''')
        shutil.copy(self.bin / "conda", prefix / "bin")
        shutil.copy(self.bin / "conda", prefix / "bin/_conda_completer")
        for mode in ("-y", "-y", "--doctor"):
            self.invoke("--only", "task", mode)
        self.assertEqual(self.log.read_text().splitlines(), ["generate"])
        self.assertEqual((self.home / ".zshrc").read_text(), "mine")
        self.assertEqual((self.home / ".condarc").read_text(), "channels: [conda-forge]")
        self.assertIn("compdef", (prefix / "var/init/conda.zsh").read_text())

    def wizard(self, replies, no_color=False):
        master, slave = pty.openpty()
        env = dict(self.env, TERM="xterm-256color")
        if no_color:
            env["NO_COLOR"] = "1"
        with subprocess.Popen([BASH, str(ROOT / "init.sh"), *ROOT_FLAGS], cwd=self.tmp, env=env,
                              stdin=slave, stdout=slave, stderr=slave) as process:
            try:
                os.write(master, replies.encode())
                data = bytearray()
                deadline = time.monotonic() + 30
                while time.monotonic() < deadline:
                    if select.select([master], [], [], 0.05)[0]:
                        data.extend(os.read(master, 4096))
                    elif process.poll() is not None:
                        break
                self.assertEqual(process.poll(), 0, data.decode())
                return data.decode()
            finally:
                if process.poll() is None:
                    process.kill()
                os.close(slave)
                os.close(master)

    def test_wizard_cancel_and_no_color(self):
        out = self.wizard("1, 3\nn\n", no_color=True)
        self.assertIn("node@lts", out)
        self.assertIn("jq@", out)
        self.assertNotIn("rust@", out)
        self.assertNotIn("\033[", out)
        self.assertIn("Cancelled", out)
        self.unchanged()

    def test_wizard_confirm(self):
        out = self.wizard("packages\ny\n")
        self.assertIn("\033[", out)
        self.assertIn("1/1", out)
        self.assertIn("Ready", out)
        self.unchanged()

    def test_activation_from_bash_does_not_modify_shell_files(self):
        self.stub("mise", '[[ $1 == activate && $2 == bash ]]; echo "export INIT_TEST_ACTIVE=1"')
        result = subprocess.run([BASH, "-c", 'source "$1"; [[ $INIT_TEST_ACTIVE == 1 ]]',
                                 "bash", str(ROOT / "dotfiles/activate")], cwd=self.tmp,
                                env=self.env)
        self.assertEqual(result.returncode, 0)
        self.unchanged()

    def test_failed_activation_never_runs_partial_output(self):
        self.stub("mise", """echo 'touch "$HOME/partial"'; exit 42""")
        loaders = [(BASH, ROOT / "dotfiles/activate")]
        if shutil.which("zsh"):
            rc = self.home / ".zshrc"
            rc.symlink_to(ROOT / "dotfiles/zshrc")
            loaders.extend([(shutil.which("zsh"), ROOT / "dotfiles/activate"),
                            (shutil.which("zsh"), rc)])
        for shell, loader in loaders:
            with self.subTest(shell=shell, loader=loader):
                p = subprocess.run([shell, "-f", "-c", 'source "$1"', "shell", str(loader)],
                                   cwd=self.tmp, env=self.env, capture_output=True, text=True)
                self.assertFalse((self.home / "partial").exists())
                self.assertNotEqual(p.returncode, 0)
                self.assertIn("mise", p.stderr)

    def test_rootless_shell_on_minimal_host(self):
        (self.bin / "git").unlink()
        (self.bin / "zsh").unlink()
        self.stub("uname", 'if [[ $1 == -s ]]; then echo Linux; else echo aarch64; fi')
        out = self.invoke("--profile", "shell", "--no-sudo", "-n")
        self.assertIn("conda:git@latest", out)
        self.assertIn("conda:zsh@latest", out)
        self.assertNotIn("miniforge3", out)
        self.unchanged()
        out = self.invoke("--profile", "shell", "--sudo", "-n")
        self.assertNotIn("conda:git", out)
        self.assertIn("apt-get", out)
        self.unchanged()
        self.stub("mise", r'''
case "$1" in
  install) echo "$*" >> "$LOG"; touch "$HOME/installed" ;;
  --version) echo 2026.12.19 ;;
  which) echo "$HOME/standalone" ;;
  ls) if [[ -e $HOME/installed ]]; then echo 'conda:zsh 5.9 init-zsh.toml latest'; fi ;;
  bin-paths) if [[ -e $HOME/installed ]]; then echo zsh; fi ;;
  *) exit 78 ;;
esac''')
        (self.home / "standalone").write_text('#!/bin/bash\n[[ $1 == -fn ]]\n')
        (self.home / "standalone").chmod(0o755)
        self.invoke("--only", "dotfiles", "-y")
        self.invoke("--only", "dotfiles", "--doctor")
        self.assertIn('"conda:zsh" = "latest"', (self.home / ".config/mise/conf.d/init-zsh.toml").read_text())
        self.assertEqual(self.log.read_text(), "install --jobs 4 conda:zsh@latest\n")

    def test_linux_package_plans(self):
        self.stub("uname", 'if [[ $1 == -s ]]; then echo Linux; else echo x86_64; fi')
        for mgr, expected in (("apt-get", "build-essential"), ("dnf", "gcc-c++"),
                              ("pacman", "base-devel")):
            out = self.invoke("--only", "native", "--sudo", "-n")
            self.assertIn(mgr, out)
            self.assertIn(expected, out)
            (self.bin / mgr).unlink()
        self.unchanged()

    def test_higher_precedence_global_config_cannot_fake_success(self):
        self.stub("mise", r'''
case "$1" in
  bin-paths) echo node ;;
  ls) echo 'node  18.1.0  ~/.config/mise/config.toml  18' ;;
  --version) echo '2026.12' ;;
  *) exit 88 ;;
esac''')
        out = self.invoke("--doctor", "--only", "node", status=1)
        self.assertIn("node@lts", out)
        self.unchanged()

    def test_uninstalled_global_default_is_checked_before_download(self):
        self.stub("mise", r'''
case "$1" in
  ls)
    if [[ $* != *--installed* ]]; then
      echo 'node  18 (missing)  ~/.config/mise/config.toml  18'
    fi ;;
  install) echo unexpected >> "$LOG"; exit 77 ;;
esac''')
        out = self.invoke("--only", "node", "--yes", status=1)
        self.assertIn("Different mise default", out)
        self.unchanged()

    def test_missing_version_is_not_satisfied_by_another_tools_binary(self):
        self.stub("mise", r'''
case "$1" in
  ls) echo 'node  26 (missing)  ~/.config/mise/config.toml  lts' ;;
  bin-paths) echo node ;;
esac''')
        out = self.invoke("--only", "node", "--doctor", status=1)
        self.assertIn("Missing active tools", out)
        self.unchanged()

    def test_failure_during_download_releases_lock(self):
        self.stub("curl", 'exit 28')
        self.invoke("--only", "conda", "-y", status=28)
        self.unchanged()

    def test_miniforge_digest_prevents_execution(self):
        self.stub("curl", r'''
while [[ $1 != -o ]]; do shift; done
echo 'touch "$HOME/executed"' > "$2"
''')
        self.assertIn("SHA-256", self.invoke("--only", "task", "-y", status=1))
        self.unchanged()

    def test_mise_parent_link_cannot_redirect_writes(self):
        (self.home / ".config").symlink_to(self.tmp)
        self.assertIn("symlink", self.invoke("--only", "node", "-y", status=1))
        self.assertFalse((self.tmp / "mise").exists())
        self.assertEqual(self.log.read_text(), "")

    def test_installer_must_produce_valid_prefix(self):
        self.stub("curl", r'''
while [[ $1 != -o ]]; do shift; done
echo 'exit 0' > "$2"
''')
        self.stub("uname", 'if [[ $1 == -s ]]; then echo Linux; else echo aarch64; fi')
        self.stub("sha256sum", 'echo 52ee785a0d93d7ad9d917bb02acba83e4ffa86d5ea8d39e1fca34a0f88493648')
        self.assertIn("incomplete", self.invoke("--only", "conda", "-y", status=1))
        self.unchanged()

    def test_skip_never_installs_a_hidden_prerequisite(self):
        (self.bin / "zsh").unlink()
        (self.bin / "git").unlink()
        self.stub("uname", 'if [[ $1 == -s ]]; then echo Linux; else echo aarch64; fi')
        out = self.invoke("--profile", "full", "--skip", "shell", "--dry-run")
        self.assertNotIn("conda:git", out)
        self.assertNotIn(".zshrc", out)
        self.invoke("--only", "shell", "--skip", "git", "--sudo", "-n", status=2)
        self.invoke("--only", "shell", "--skip", "zsh", "-n", status=2)
        self.unchanged()

    def test_zsh_backup_is_restored_if_linking_fails(self):
        self.stub("zsh", 'exit 0')
        self.stub("ln", 'exit 44')
        rc = self.home / ".zshrc"
        rc.write_text("keep me")
        self.invoke("--only", "dotfiles", "--backup-zshrc", "-y", status=1)
        self.assertEqual(rc.read_text(), "keep me")
        self.assertFalse((self.home / ".init.lock").exists())

    def test_interrupt_during_link_does_not_strand_backup(self):
        self.stub("zsh", 'exit 0')
        self.stub("ln", 'kill -TERM "$PPID"')
        rc = self.home / ".zshrc"
        rc.write_text("keep me")
        self.invoke("--only", "dotfiles", "--backup-zshrc", "-y", status=143)
        self.assertEqual(rc.read_text(), "keep me")
        self.assertFalse((self.home / ".init.lock").exists())

    def test_legacy_entrypoints_share_safety_checks(self):
        self.assertIn("missing", self.invoke("--only", "task", status=1,
                                            script="scripts/doctor.sh").lower())
        self.stub("curl", "exit 28")
        self.invoke(script="scripts/install-miniforge.sh", status=28)
        self.unchanged()

    def test_download_matrix(self):
        for platform, suffix in (("linux-x64", "Linux-x86_64"),
                                 ("linux-arm64", "Linux-aarch64"),
                                 ("macos-x64", "MacOSX-x86_64"),
                                 ("macos-arm64", "MacOSX-arm64")):
            script = r'''
set -eu
source "$1"
platform=$2
release_asset mise
echo "$url $digest"
release_asset forge
echo "$url $digest"
'''
            data = subprocess.check_output(
                [BASH, "-c", script, "test", str(ROOT / "scripts/lib/download.sh"), platform],
                cwd=self.tmp, env=self.env, text=True)
            mise, forge = data.splitlines()
            self.assertIn("https://github.com/jdx/mise/releases/download/v", mise)
            self.assertIn("https://github.com/conda-forge/miniforge/releases/download/", forge)
            self.assertTrue(mise.split()[0].endswith(platform + ".tar.gz"))
            self.assertTrue(forge.split()[0].endswith(suffix + ".sh"))
            for url in (mise, forge):
                self.assertRegex(url.split()[1], "^[0-9a-f]{64}$")
        self.unchanged()

    def test_mise_tasks_cannot_install_unselected_tools(self):
        try:
            import tomllib
        except ImportError:
            self.skipTest("TOML check needs Python 3.11+")
        catalog = tomllib.loads((ROOT / "mise.toml").read_text())
        self.assertFalse(catalog["settings"]["system_packages"]["sudo"])
        self.assertFalse(catalog["settings"].get("auto_install", True))
        self.assertFalse(catalog["settings"].get("task", {}).get("run_auto_install", True))
        out = self.invoke("--only", "tools", "--dry-run")
        for name, version in catalog["tools"].items():
            self.assertIn(f"{name}@{version}", out)
        self.unchanged()
