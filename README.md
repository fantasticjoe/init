# init
![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)

Copyright (c) 2026 Zhouyue Zhu

One-shot setup script for a new server: installs zsh, Oh My Zsh, and a curated
plugin set, then updates `~/.zshrc`. Runs straight from a pipe, asks before it
changes anything, and leaves no temp files behind.

# Usage

One-liner, nothing to download first:

```bash
curl -fsSL https://raw.githubusercontent.com/<user>/init/main/init.sh | bash
```

It still asks before doing anything: stdin carries the script in that mode, so
prompts are read from `/dev/tty`. You get a short menu:

```
  1) Quick setup   recommended defaults
  2) Custom        choose each step
  3) Quit
```

Then it prints the plan and asks once more before touching the machine.

Fully unattended (CI, cloud-init, Dockerfile):

```bash
curl -fsSL https://raw.githubusercontent.com/<user>/init/main/init.sh | bash -s -- --yes
```

With no terminal at all, every step takes its default without prompting.
Or clone and run it locally:

```bash
./init.sh --dry-run
```

## Options

| Option | Effect |
| --- | --- |
| `-y`, `--yes` | Accept every default; never prompt |
| `-n`, `--dry-run` | Print the plan, change nothing |
| `--uninstall` | Undo the `~/.zshrc` changes and remove the cloned plugins |
| `--miniforge` / `--no-miniforge` | Install Miniforge3 (off by default) |
| `--no-packages` | Skip the system package install |
| `--no-omz` | Skip the Oh My Zsh install |
| `--no-plugins` | Skip the plugin install |
| `--no-zshrc` | Do not touch `~/.zshrc` |
| `--no-chsh` | Do not change the default shell |
| `--no-conda-init` | Skip `conda init zsh` after installing Miniforge3 |
| `--full-upgrade` | Arch/Manjaro: use `pacman -Syu` instead of `pacman -Sy` |
| `--mirror cn` | Download from mirrors reachable in mainland China |
| `--no-color` | Disable colored output |
| `-h`, `--help` | Show help |

Every step reports `ok` / `--` / `FAILED` in a summary at the end, and the exit
code is non-zero if any step failed.

# Download mirrors

GitHub can be slow or unreachable from some networks. `--mirror cn` switches
every download the script makes:

```bash
curl -fsSL https://gitee.com/<user>/init/raw/main/init.sh | bash -s -- --mirror cn
```

| What | Default | `--mirror cn` |
| --- | --- | --- |
| Oh My Zsh installer + repo | github.com | `gitee.com/mirrors/oh-my-zsh` |
| Miniforge3 installer | github.com | TUNA (`mirrors.tuna.tsinghua.edu.cn`) |
| Plugin clones | github.com | through `GITHUB_PROXY` |

`GITHUB_PROXY` is a prefix applied to `github.com` URLs (default with
`--mirror cn`: `https://ghfast.top/`). Set it yourself to pick a different
proxy, with or without `--mirror`:

```bash
GITHUB_PROXY=https://your.proxy/ ./init.sh
```

When a download fails and no mirror is configured, the script suggests
`--mirror cn` rather than just reporting the error. System packages come from
whatever repositories the machine is already configured with, and conda
channels are left at their defaults.

# What it writes to `~/.zshrc`

Everything the script owns lives in one block:

```zsh
export ZSH="$HOME/.oh-my-zsh"
# >>> init.sh managed block >>>
# Managed by init.sh - re-running the script rewrites this block.
ZSH_THEME="ys"
plugins=(git z zsh-autosuggestions conda-zsh-completion extract zsh-syntax-highlighting)
# <<< init.sh managed block <<<
source $ZSH/oh-my-zsh.sh
```

- The block is inserted before the line that loads oh-my-zsh, because settings
  after that line have no effect. A new or empty `~/.zshrc` is seeded with the
  two lines above so it actually works; if an existing file never loads
  oh-my-zsh, the script says so instead of writing settings that do nothing.
- A `ZSH_THEME=`/`plugins=` line of your own outside the block is **commented
  out**, never deleted, so it cannot override the block and can be restored:

  ```zsh
  #init.sh-disabled# ZSH_THEME="robbyrussell"
  ```

- Re-running rewrites the block in place. Nothing else in the file moves, and
  a run that changes nothing writes nothing (and makes no backup).
- Declining every plugin leaves the existing plugins line alone rather than
  replacing it with an empty list.

## Undo

```bash
./init.sh --uninstall
```

Removes the block, uncomments every `#init.sh-disabled#` line, and deletes the
plugin clones the script created (other plugin directories are left alone).
Running it on a `~/.zshrc` the script has touched restores the file
byte-for-byte. Oh My Zsh, Miniforge3, installed packages and the default shell
are left in place; the command prints how to undo those yourself.

# Leaves nothing behind

- Downloaded installers go to a temp file that is removed on success, on
  failure, and on `Ctrl-C` (`EXIT`/`INT`/`TERM` traps).
- An interrupted Miniforge3 install or plugin clone has its half-written
  directory removed, so the next run retries cleanly instead of treating the
  leftovers as "already installed".
- `~/.zshrc` is only rewritten when the content actually changes, so re-runs
  do not pile up backups.
- Child processes run with stdin detached, so under `curl | bash` nothing can
  consume the script itself; commands that legitimately need to prompt (sudo,
  chsh) are given the terminal explicitly.

# Features

- Install system packages: zsh, git, curl, wget, ca-certificates
  (on FreeBSD the CA package is `ca_root_nss`; on MacPorts it is `curl-ca-bundle`)
- Install Oh My Zsh
- Optional Miniforge3 install (default: No)
- Install Zsh plugins (a plugin that fails to clone is skipped and not added to `plugins=`)
- Update `~/.zshrc` with theme and plugins, in a managed block
  (see [What it writes to `~/.zshrc`](#what-it-writes-to-zshrc))
  - Skipped entirely (with a warning) if Oh My Zsh is not installed, so no
    inert config lines or orphan plugin clones are left behind
  - When the content actually changes, the old file is first backed up to
    `~/.zshrc.bak.<timestamp>`; re-runs that change nothing create no backup
  - A symlinked `~/.zshrc` (dotfile managers) is written through the link;
    a regular file is replaced atomically
  - Reversible with `--uninstall`
- Optionally set zsh as the default shell
  - Adds the zsh path to `/etc/shells` if missing (with root/sudo; prompts for
    sudo here if the package-install step was skipped earlier)
  - In non-interactive sessions `chsh` is skipped for non-root users (it would
    need a password prompt); the manual command is printed instead

# Plugins

In `plugins=(...)` order:

- git
- z
- zsh-autosuggestions
- conda-zsh-completion
- extract
- zsh-syntax-highlighting

Note: `zsh-syntax-highlighting` is placed last in the plugin list to avoid rendering issues.

# Permissions

- Root: installs system packages directly.
- Non-root sudoer: prompts for sudo password and installs system packages.
- Non-root non-sudoer: skips system package install and continues with user-space steps.

# Supported package managers

- apt-get
- dnf
- yum
- pacman
- apk
- zypper
- pkg (FreeBSD)
- port (MacPorts)
- brew (Homebrew)

# Supported systems

- macOS (Homebrew or MacPorts)
- Linux (common distros):
- Ubuntu / Debian (apt-get)
- CentOS / RHEL / Rocky / AlmaLinux (yum)
- Fedora (dnf)
- Arch / Manjaro (pacman)
- Alpine (apk)
- openSUSE (zypper)

Notes:
- FreeBSD is supported for package install via `pkg`, but Miniforge3 is not available on FreeBSD
- Arch/Manjaro uses `pacman -Sy` (no full upgrade) by default
- Opt into `pacman -Syu` (full upgrade) with `--full-upgrade`, `PACMAN_FULL_UPGRADE=1`, or the custom-setup prompt

# CPU architectures

- x86_64 / amd64
- arm64 / aarch64

# Miniforge3

- Default install path: `~/miniforge3`
- Override with `MINIFORGE_PREFIX=/your/path`
- After install, the script can run `conda init zsh` (default: Yes in interactive mode)

Non-interactive overrides:

- `MINIFORGE_INSTALL=1` to enable Miniforge3 install
- `MINIFORGE_CONDA_INIT=0` to skip `conda init zsh`
- `PACMAN_FULL_UPGRADE=1` to allow `pacman -Syu` on Arch/Manjaro

# Safety notes

- System package installs require root/sudo; if not available, the script skips that step and continues user-space setup.
- Each optional step degrades gracefully: a failure (network, missing tool, unsupported OS) is reported and the remaining steps still run.
- Interrupted installs are detected instead of silently reused: a Miniforge prefix without `bin/conda`, or a plugin directory that is not a git clone, produces an error telling you what to remove before re-running.
- On Debian/Ubuntu, `DEBIAN_FRONTEND=noninteractive` is passed via `env`; hardened sudoers configs that whitelist only `apt-get` may reject this — run the script as root in that case.
- `~/.zshrc` is backed up to `~/.zshrc.bak.<timestamp>` before it is modified (no backup when a re-run changes nothing).
- Remote installs (Oh My Zsh, Miniforge3, plugins) are fetched from official sources; review or pin versions if you need stricter supply-chain controls.

# License

MIT. See `LICENSE`.
