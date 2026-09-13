# init

Rootless-first machine bootstrap for bioinformatics and computational biology
development on macOS and Linux. [mise](https://mise.jdx.dev/) is the single
entry point for user-owned tools, shell configuration, repositories, and setup
tasks; it never receives permission to elevate privileges from this project.

## Quick start

The host must already provide `curl`, `git`, and a working POSIX user
environment. Review this repository and preview the plan before applying it:

```bash
curl https://mise.run | sh

~/.local/bin/mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --dry-run

~/.local/bin/mise bootstrap \
  --from https://github.com/fantasticjoe/init.git
```

The first run may ask for confirmation. Add `--yes` only after reviewing the
dry run when using bootstrap from a non-interactive session.

`mise` checks out this project under `$MISE_DATA_DIR/bootstrap-repo` by
default. The legacy `init.sh` URL remains available as a small compatibility
wrapper: it installs mise when needed, then runs the same `bootstrap --from`
command. It does not install system packages itself or edit shell files.

## Existing `.zshrc` files

The repository manages `~/.zshrc` as a symlink to `dotfiles/zshrc`. mise
refuses to replace an existing regular file or an unrelated symlink. This is
intentional: bootstrap does not silently discard existing configuration.

Back up the existing path under a new name, then explicitly allow the managed
link when you are ready:

```bash
mv ~/.zshrc ~/.zshrc.before-init
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --force-dotfiles
```

Choose a backup name that does not already exist. Restore that backup manually
if you decide not to use the managed configuration.

## Architecture

The ownership boundary is deliberate:

| Layer | Responsibility |
| --- | --- |
| OS / administrator | Kernel, drivers, filesystems, networking, security, shared libraries, and prerequisite system packages |
| mise / user | Dotfiles, Oh My Zsh, Zsh plugins, CLI tools, language runtimes, repositories, and bootstrap tasks |
| Miniforge / Conda | Scientific and bioinformatics environments |
| Rootless containers | Reproducible pipelines and isolated services where the host supports them |

The mise configuration sets `system_packages.sudo = false`. It declares only
the Linux prerequisites `zsh`, `git`, `curl`, and `ca-certificates` for apt,
dnf, and pacman. When one is missing and needs administrator access, mise
reports the command to run; it does not elevate. Ask the system administrator
to install it, then rerun bootstrap.

Ordinary development tools are installed in user space through `[tools]`:
Node.js LTS, stable Rust, Go, uv, jq, yq, ripgrep, fd, fzf, and bat. No
mise-managed Python replaces the scientific Conda workflow.

The configuration deliberately does not manage the login shell. mise's login
shell resource may append an unlisted shell to `/etc/shells`, which conflicts
with this project's no-system-file rule. If your site permits it and zsh is
already listed in `/etc/shells`, change it yourself:

```bash
chsh -s "$(command -v zsh)"
```

Bootstrap remains fully useful when an HPC site disables `chsh`.

## Supported systems

- macOS on Intel (`x86_64`) and Apple Silicon (`arm64`)
- Linux on `x86_64` and `aarch64`, including Ubuntu workstations, servers,
  and HPC/login nodes with the required host prerequisites

The Linux package declarations cover apt, dnf, and pacman hosts. Other Linux
distributions can still use the user-space parts after an administrator
provides `zsh`, `git`, `curl`, and trusted CA certificates.

This project does not install Docker or configure containers. Rootless Podman
is a suitable future workstation/server layer; Apptainer or Singularity is
often the site-managed choice on HPC. Do not assume rootless container storage
works on NFS, Lustre, or GPFS home directories; follow local storage policy.

## Miniforge

Bootstrap installs the official Miniforge release at `~/miniforge3`. The
installer supports Linux `x86_64`/`aarch64` and macOS `x86_64`/`arm64`, verifies
that `~/miniforge3/bin/conda` is executable, and refuses to overwrite an
incomplete prefix. Move an incomplete installation aside or repair it before
rerunning bootstrap.

The bootstrap task always applies:

```bash
conda config --set auto_activate_base false
```

The managed zshrc sources `~/miniforge3/etc/profile.d/conda.sh` directly. It
does not run `conda init`, so Conda never rewrites the file. The `conda` command
and `conda activate ENV` are available after opening a new zsh session, while
the base environment remains inactive by default.

Use mise and uv for ordinary Python utilities. Keep Scanpy, scvi-tools,
PyTorch/CUDA, Snakemake, Bioconda-heavy stacks, and project scientific
environments in Miniforge. Use containers where pipeline-level reproducibility
requires them.

## Idempotency and repository safety

Repeated `mise bootstrap` runs converge on the declared state. Existing valid
Git checkouts and Miniforge installations are reused; the zshrc is a single
managed symlink; and the Conda setting is idempotent. mise refuses dirty Git
repositories, mismatched origins, non-Git repository targets, and dotfile
conflicts instead of resetting or deleting them.

Routine reruns do not update existing Oh My Zsh or plugin checkouts. Use the
explicit update workflow below; it only accepts clean, fast-forward updates.

## Updating

Refresh the bootstrap project and declared repositories, then converge again:

```bash
mise bootstrap \
  --from https://github.com/fantasticjoe/init.git \
  --update
```

If a managed repository is dirty, preserve or commit the changes before
updating. mise will not reset it. Preview an update with `--dry-run` when the
machine has local customization.

## Troubleshooting

Inspect the complete declarative state and the active tool versions:

```bash
mise doctor
mise ls --current
mise bootstrap status
mise run doctor
~/miniforge3/bin/conda info
```

Useful narrower checks include:

```bash
mise bootstrap packages status --missing
mise bootstrap repos status
mise bootstrap dotfiles status
```

Missing system packages are an administrator boundary, not a reason to rerun
bootstrap with elevated privileges. On an HPC system, site policy may also
prevent changing the login shell or using external networks; the administrator
must provide prerequisites or an approved mirror/cache.

## License

MIT. See `LICENSE`.
