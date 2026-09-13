# Technical Design

## Boundaries

`mise.toml` is the bootstrap contract. Mise owns user-space tools, repository
checkout/update, dotfile links, and task orchestration. A single small
`scripts/install-miniforge.sh` helper is retained because installer selection,
prefix validation, and Conda configuration are not portable declarative mise
primitives. It must never call sudo or mutate a user shell file.

The operating system administrator remains responsible for kernels, drivers,
mounts, security, networking, and any unavailable prerequisite packages. Mise
system-package declarations are informational/minimal only and explicitly have
sudo disabled.

## Configuration shape

- `[settings]`: `system_packages = false` or minimal prerequisites as supported
  by the installed mise version, with `system_packages.sudo = false`.
- `[tools]`: `uv`, Node LTS, stable Rust, Go, and the requested small CLI set.
- `[[repositories]]`: Oh My Zsh and third-party plugin repositories targeting
  `$HOME`; repository entries must be non-destructive and idempotent.
- `[tasks]`: a `bootstrap` task that runs Miniforge installation/configuration,
  and a `doctor` task for local diagnostics. Tasks use `run`/`depends` only and
  do not implement a package-manager framework.
- `[dotfiles]` or the current mise dotfile resource syntax: link
  `dotfiles/zshrc` to `$HOME/.zshrc` with conflict/backup behavior documented.

## Miniforge helper

The helper computes the official Miniforge release asset from `uname -s` and
`uname -m`, maps Linux arm64 to aarch64 and macOS aarch64 to arm64, downloads
to a temporary file, installs to `~/miniforge3`, and validates executable
`bin/conda`. Existing valid installs are reused; an existing prefix without
`bin/conda` fails with a remediation message. After installation/reuse it runs
`conda config --set auto_activate_base false` and verifies the resulting config
without invoking `conda init`.

## Shell and repository safety

The managed zshrc is a complete source file, not a patch block. Its exact
contents are versioned in git and include guarded Oh My Zsh, Conda, and mise
activation. Existing `.zshrc` conflicts are handled by mise's documented
dotfile safety mechanism; the README tells users how to back up/opt in.

Oh My Zsh and plugin repositories are only cloned when their targets do not
exist. Dirty or non-git directories are reported as conflicts and left intact.
No installer curl script, dynamic shell edits, `chsh`, `/etc/shells` edits, or
rootful container setup is performed.

## Compatibility wrapper

`init.sh` becomes a small seed wrapper for users of the old URL. It installs
mise only when absent using the official `mise.run` installer, then executes
the documented remote bootstrap command. It does not parse package managers,
prompt, call sudo, install Oh My Zsh, edit `.zshrc`, or install Miniforge
directly.
