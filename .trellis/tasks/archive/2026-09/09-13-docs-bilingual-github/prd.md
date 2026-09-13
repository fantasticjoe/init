# Improve bilingual documentation and GitHub repository metadata

## Goal

Make the repository approachable to English- and Chinese-speaking users by
rewriting the README as a complete bilingual tutorial, including a usable
mainland-China acceleration path, and update the public GitHub repository
description/topics with `gh`.

## Requirements

### Documentation

- Rewrite `README.md` as one canonical bilingual document. English and
  Simplified Chinese must cover the same operational facts, with stable
  heading anchors and a language navigation table near the top.
- Keep the mise workflow as the primary path with exact commands for fresh
  install, dry-run, normal bootstrap, update, local checkout, and diagnostics.
- Explain prerequisites, managed files, existing `.zshrc` handling, explicit
  Conda activation, dirty repositories, incomplete Miniforge prefixes, and
  recovery steps.
- Add a mainland-China networking section in both languages. It must clearly
  label third-party GitHub proxies/mirrors as optional and availability-
  dependent, show commands for the mise installer and source checkout where
  possible, provide local-checkout/institutional-proxy fallbacks, and include
  supply-chain inspection guidance.
- Document in both languages the rootless boundary, supported OS/architectures,
  Miniforge non-auto-activation and no `conda init`, user-file safety, and
  HPC/container limitations.

### GitHub metadata

- Use `gh repo edit fantasticjoe/init` after authentication is available.
- Replace the stale description with a concise rootless-first
  bioinformatics/developer-bootstrap description.
- Add only the relevant topics `mise`, `dotfiles`, `zsh`, `bioinformatics`,
  `computational-biology`, `developer-environment`, and `rootless`.
- Do not change visibility, branch protection, issues, or other repository
  settings. If authentication remains unavailable, report the exact commands
  needed to finish this step.

## Acceptance Criteria

- [x] README contains parallel English and Simplified Chinese tutorials,
  architecture, supported-platform, Miniforge, update, safety,
  troubleshooting, and mainland-China acceleration guidance.
- [x] Commands are syntactically correct and consistent with the current
  mise-based repository; no bootstrap implementation files are changed.
- [x] Mirror instructions distinguish external services from official sources,
  include a usable local/institutional fallback, and warn about downloaded
  content verification.
- [x] Existing `.zshrc`, dirty repositories, incomplete Miniforge, rootless
  limits, and no-automatic-sudo behavior are documented in both languages.
- [x] `gh repo edit` changes only the intended description/topics, or the
  authentication blocker and exact rerun command are recorded.
- [x] Markdown/link/static checks pass and the change is committed.

## Constraints

- Do not change `mise.toml`, `init.sh`, `dotfiles/zshrc`, or helper scripts.
- Do not add or maintain a mirror service, guarantee third-party availability,
  or imply that a proxy is an official upstream.
- Do not translate historical commits, license text, or Trellis internals.
