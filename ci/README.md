# Testing server bootstrap

Read the run for the commit you plan to deploy in [GitHub Actions](https://github.com/fantasticjoe/init/actions). Each workflow has a manual **Run workflow** entry. Choose a trusted ref for live installations.

| Workflow | Automatic trigger | Evidence |
| --- | --- | --- |
| [CI](../.github/workflows/check.yml) | Push and pull request | Bash parsing, ShellCheck, actionlint, offline tests, timing budgets and the kit |
| [Compatibility](../.github/workflows/compatibility.yml) | Push and pull request | System Bash and the offline suite on Unix, Zsh parsing on macOS, kit creation on Windows |
| [Integration](../.github/workflows/integration.yml) | Push to main | Fresh distro containers with package managers, account policies and actual downloads |
| [Nightly](../.github/workflows/nightly.yml) | Daily at 19:37 UTC, 03:37 in Shanghai | All tools, Miniforge, Git checkouts, dotfiles, activation, diagnostics and offline rerun |
| [Release](../.github/workflows/release.yml) | Published GitHub release | Reuse all four checks, build twice, download the artifact and check SHA-256 before attaching both files |

## Coverage

- Compatibility runs on Ubuntu 22.04, 24.04 and 26.04 (x64 and ARM64), macOS 15 and 26 (Intel and Apple Silicon), Windows Server 2025 x64 and Windows 11 ARM64. On Windows, check that the archive contains Unix line endings and modes and that Git Bash rejects installation.
- Integration runs on Debian 12 and 13, Ubuntu 22.04, 24.04 and 26.04, Rocky Linux 9 and 10, AlmaLinux 9 and 10, Fedora, Arch and Amazon Linux 2023. Images use x64 with a second Debian 13 job on ARM64. The Alpine job checks the unsupported musl diagnostic. Containers share the Linux runner kernel.
- A fresh account without sudo installs jq, recovers from a broken proxy and repeats offline. On Debian 13 it also installs Git and Zsh in user space. A separate account has sudo for one package manager. It installs the missing host packages and compiles C++ on Debian 13, Rocky 9 and Arch. Debian 13 x64 exercises a loopback-only OpenSSH server with an ephemeral key, no TTY and strict host verification.
- Nightly runs the packaged full profile in an isolated home on Linux x64 and ARM64 and on Intel and Apple Silicon Macs. Network availability, upstream signatures and binary compatibility can affect these runs. Look for the first failed command in the log before retrying.
- Offline tests cover concurrent installers, partial transfers, incorrect hashes, config conflicts, cancellation, interrupted backups and pseudo-terminal interactions. CI records seven-run medians in the job summary. The startup, full preview and already-installed Git budgets are 250, 400 and 500 ms respectively. Review runner load and compare samples before changing these limits.

## Reproduce a run

Run from the checkout as an ordinary user. The first group uses local tools only. Use Python 3.11+ for TOML checks. The CI test entry point fails on an empty suite or any skipped test. The benchmark requires Git on the system path.

```bash
python3 -B ci/test.py
shellcheck -ax init.sh scripts/*.sh ci/*.sh dotfiles/activate
actionlint
python3 -B ci/benchmark.py
python3 -B ci/kit.py
```

The following checks use the network and disk space. The container driver needs a Linux Docker daemon. It mounts only a fresh copy of the kit and test scripts, read-only. Never run `distro.sh` on a host. Full installations use a temporary home that is removed on exit. Both commands regenerate the local kit in `dist/`.

```bash
bash ci/container.sh debian:13-slim
bash ci/full.sh
```

Review [image digests](images.lock) against the registry manifest index for each tag using `docker buildx imagetools inspect IMAGE:TAG`. Update tags and digests together. Verify the required platforms, rerun Integration and review any base-image changes. For GitHub actions, update the pinned commit and the version comment together.

## Rehearse a release

Choose **Release → Run workflow** on main. This verifies all gates and leaves the `init-kit` artifact available for 14 days. It creates no tag or release. On a published release event only the attachment job receives write access. It does not check out code or overwrite existing release assets. Publication happens before this event, so a failed run leaves the release without verified new assets. Check the run before advertising the download.
