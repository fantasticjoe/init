# Design: Bilingual README and GitHub Metadata

## Document structure

`README.md` remains the single canonical entry point. A compact language table
links to the English and Simplified Chinese sections. Each language has the
same heading sequence so readers can compare operational details without
maintaining two drifting files:

1. Overview and quick navigation
2. Quick start tutorial
3. Existing `.zshrc` and user-file safety
4. Architecture and rootless boundary
5. Supported systems and HPC/container notes
6. Miniforge and Conda workflow
7. China mainland network acceleration
8. Updating and repository safety
9. Diagnostics and troubleshooting
10. License

The English section comes first for compatibility with existing links. Chinese
headings use explicit HTML anchors where GitHub's generated anchors would not
be stable across punctuation or bilingual text.

## Tutorial contracts

- Commands use the repository's current `mise bootstrap --from` interface and
  preserve the `init.sh` compatibility wrapper as an alternative.
- The default commands use official HTTPS URLs. Mirror commands are visibly
  marked optional, and every mirror subsection provides a local checkout or
  approved proxy/cache fallback.
- The China section names the tested TUNA Miniforge mirror for the installer,
  while treating GitHub proxy domains as examples that may disappear or return
  errors. It instructs users to inspect URLs, checksums/signatures where
  available, and the downloaded script before execution.
- Safety language reflects the implementation: no automatic `sudo`, no
  `/etc/shells` edits, no `conda init`, no reset/delete of dirty checkouts, and
  no overwrite of an incomplete `~/miniforge3` prefix.

## Metadata boundary

Use one `gh repo edit` command with only `--description` and repeated
`--add-topic` options. First inspect `gh auth status`; if the token is invalid,
do not attempt API workarounds. Report `gh auth login -h github.com` and the
exact metadata command for the user to rerun.

## Rollback

README changes are confined to one file and can be reverted independently.
GitHub metadata can be restored with a second `gh repo edit` command using the
previous description and by removing topics only if the user explicitly asks;
this task does not modify unrelated repository settings.
