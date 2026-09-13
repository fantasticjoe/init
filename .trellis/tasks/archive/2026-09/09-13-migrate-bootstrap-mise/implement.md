# Implementation Plan

1. Inspect old behavior and current repository state; preserve unrelated user
   changes and identify only the old bootstrap responsibilities.
2. Add `mise.toml`, `dotfiles/zshrc`, and the minimal Miniforge/doctor helpers.
   Remove the imperative body of `init.sh` or replace it with the compatibility
   seed wrapper.
3. Rewrite README with fresh install, update, platform, architecture,
   idempotency, safety, and troubleshooting guidance.
4. Validate TOML syntax with an available parser, inspect mise configuration
   statically, run ShellCheck on remaining shell scripts, and grep for forbidden
   sudo/pacman/conda-init patterns.
5. Use a temporary HOME for helper smoke tests where dependencies permit; do
   not alter the developer's real shell configuration.
6. Run the final Trellis quality checks and record limitations, especially that
   system prerequisites and HPC container storage remain administrator/site
   concerns.
