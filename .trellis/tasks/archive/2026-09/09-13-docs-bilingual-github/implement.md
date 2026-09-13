# Implementation Plan

1. [x] Confirm the task is approved, update the planning artifacts, and start
   the Trellis task.
2. [x] Load the before-development project guidance and inspect the current
   mise commands, scripts, and GitHub authentication state.
3. [x] Rewrite `README.md` with mirrored English/Simplified Chinese sections,
   copy-paste commands, safety boundaries, and the China acceleration/fallback
   tutorial.
4. [x] Check every documented command and URL against `mise.toml`, `init.sh`,
   and the helper scripts; do not change implementation files.
5. [x] Run Markdown/link checks available in the repository, shell/config
   syntax checks required by the project quality spec, and a diff review.
6. [x] Attempt the scoped `gh repo edit` metadata update. If authentication is
   still invalid, preserve the README work and report the exact re-auth command
   and metadata command.
7. [x] Run the Trellis quality check, update specs only if a durable convention
   was discovered, commit the changes, and finish/archive the task.

## Validation commands

```bash
git diff --check
python3 - <<'PY'
from pathlib import Path
text = Path('README.md').read_text()
assert '中文' in text and 'English' in text
assert 'mise bootstrap' in text
PY
bash -n init.sh scripts/install-miniforge.sh scripts/doctor.sh
zsh -n dotfiles/zshrc
mise fmt --check
mise tasks validate
gh auth status
```

`mise` was not installed in the current shell, so its two checks are expected
to be reported as unavailable unless the user installs mise before a rerun.
The final diff must contain documentation/task artifacts only unless the
explicitly scoped GitHub metadata command succeeds remotely.
