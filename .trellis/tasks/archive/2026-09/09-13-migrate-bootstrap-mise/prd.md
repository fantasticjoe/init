# Migrate bootstrap to mise

## Goal

Make mise the single, rootless-first entry point for this bioinformatics
developer-machine bootstrap. Replace the large imperative `init.sh` workflow
with declarative mise configuration, managed dotfiles, user-space tools, and a
small idempotent Miniforge helper.

## Requirements

- Add a valid `mise.toml` with `[settings] system_packages.sudo = false`.
- Keep only minimal prerequisite system packages; manage ordinary CLI tools and
  language runtimes through mise `[tools]`.
- Manage Oh My Zsh and the existing third-party plugins as user-owned git
  repositories, preserving safe/idempotent behavior.
- Manage `dotfiles/zshrc` declaratively and load mise plus Conda explicitly
  without `conda init` or dynamic append/grep/sed edits.
- Install Miniforge rootlessly at `~/miniforge3` for Linux and macOS x86_64 and
  arm64/aarch64, detect incomplete installs, and disable base auto-activation.
- Keep login-shell changes best-effort and never modify `/etc/shells` or invoke
  sudo automatically.
- Rewrite the README around the mise workflow, architecture, supported systems,
  update/doctor commands, and scientific-environment boundaries.
- Remove the old package-manager/probing and interactive bootstrap
  implementation; retain at most a tiny compatibility wrapper.

## Acceptance Criteria

- [ ] `mise.toml` parses and declares rootless settings, tools, repositories,
      dotfiles, and bootstrap tasks without partial-upgrade or sudo behavior.
- [ ] `mise bootstrap` is documented as the fresh-machine entry point and
      rerunning it converges without destructive clones, duplicate shell config,
      or Miniforge reinstall.
- [ ] `dotfiles/zshrc` contains valid plugin ordering, explicit Conda loading,
      `auto_activate_base` policy documentation/task, and one mise activation
      source of truth.
- [ ] Miniforge helper verifies executable `bin/conda`, supports all required
      OS/architectures, and handles incomplete prefixes clearly.
- [ ] No repository path contains `pacman -Sy`, `conda init`, automatic sudo,
      or the old package-manager detection logic.
- [ ] README documents root/admin responsibilities, rootless limitations,
      troubleshooting, exact install/update commands, and known limitations.
- [ ] TOML, ShellCheck (when available), and repository-level static checks pass.
