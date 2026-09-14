# Quality Guidelines

> Code quality standards for backend development.

---

## Overview

<!--
Document your project's quality standards here.

Questions to answer:
- What patterns are forbidden?
- What linting rules do you enforce?
- What are your testing requirements?
- What code review standards apply?
-->

This repository is a small POSIX bootstrap project. Configuration is
declarative in `mise.toml`; shell is limited to compatibility and narrowly
scoped validation helpers under `scripts/`.

## Bootstrap Contract

### 1. Scope / Trigger

Use this contract for changes to `mise.toml`, `init.sh`, `dotfiles/zshrc`, or
bootstrap helper scripts. Bootstrap runs as the unprivileged user on macOS,
Linux workstations, servers, and HPC login nodes.

### 2. Signatures

```text
mise bootstrap --from https://github.com/fantasticjoe/init.git [--dry-run|--yes|--update]
scripts/install-miniforge.sh
scripts/doctor.sh
```

The compatibility wrapper may install `~/.local/bin/mise` with
`https://mise.run`, then forwards its arguments to the remote bootstrap.

### 3. Contracts

- `mise.toml` sets `system_packages.sudo = false` and declares only minimal
  host prerequisites in `[bootstrap.packages]`.
- `[tools]` owns user-space developer tools and runtimes; no ordinary CLI is
  added to an OS package manager when mise can manage it.
- `[bootstrap.repos]` owns clean, origin-matching Oh My Zsh and plugin
  checkouts. mise must refuse dirty or conflicting paths.
- `[dotfiles]` links `dotfiles/zshrc` to `~/.zshrc`; no helper appends or edits
  shell configuration.
- The Miniforge helper owns `~/miniforge3`, verifies executable
  `~/miniforge3/bin/conda`, and applies `conda config --set
  auto_activate_base false` without running `conda init`.
- No bootstrap path calls `sudo`, edits `/etc/shells`, or installs rootful
  containers.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Valid `bin/conda` exists | Reuse prefix and reapply/verify the auto-activation setting |
| Prefix exists without executable `bin/conda` | Fail with repair guidance; never overwrite it |
| Unsupported OS/architecture | Fail clearly before downloading |
| Miniforge installer fails | Leave the incomplete prefix visible for repair and return non-zero |
| Existing dotfile/repo conflicts | Let mise refuse the conflict; never reset or delete local data |
| Missing privileged package | Report the administrator action; never elevate automatically |

### 5. Good / Base / Bad Cases

- Good: three consecutive bootstrap runs leave the same clean repositories,
  symlink, and Conda policy.
- Base: a host administrator preinstalls `zsh`, `git`, `curl`, and CA
  certificates; mise applies only user-owned resources.
- Bad: a helper uses `pacman -Sy`, invokes `sudo`, runs `conda init`, or treats
  an existing Miniforge directory as a valid installation without checking
  `bin/conda`.

### 6. Tests Required

- Parse `mise.toml` with a TOML parser and run `mise fmt --check` and
  `mise tasks validate` with the current mise release.
- Run `bash -n` on all shell helpers and `zsh -n` on `dotfiles/zshrc`.
- In a temporary `HOME`, assert that the Miniforge helper rejects an
  incomplete prefix, installs a fresh prefix, reuses it on subsequent runs,
  and reports the canonical `auto_activate: False` output accepted by Conda.
- In a temporary `HOME`, assert explicit `conda activate` works while a new
  shell does not start in `base`.
- Run `scripts/doctor.sh` against a complete temporary installation and grep
  the repository for forbidden `pacman -Sy`, `conda init`, and executable
  `sudo` usage.

### 7. Wrong vs Correct

Wrong:

```bash
installer="$(mktemp /tmp/miniforge.XXXXXX)"
bash "$installer" -b -p "$HOME/miniforge3"
```

Correct:

```bash
temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/miniforge3.XXXXXX")"
installer="$temp_dir/Miniforge3-MacOSX-arm64.sh"
curl -fsSL "$url" -o "$installer"
bash "$installer" -b -p "$HOME/miniforge3"
```

Current Miniforge installers inspect `$0` and require the downloaded path to
end in `.sh`. Current Conda may print `auto_activate: False` when queried via
the `auto_activate_base` alias, so verification must accept both spellings.

---

## Forbidden Patterns

<!-- Patterns that should never be used and why -->

(To be filled by the team)

---

## Required Patterns

<!-- Patterns that must always be used -->

(To be filled by the team)

---

## Testing Requirements

<!-- What level of testing is expected -->

(To be filled by the team)

---

## Code Review Checklist

<!-- What reviewers should check -->

(To be filled by the team)
