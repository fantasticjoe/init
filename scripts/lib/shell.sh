# shellcheck shell=bash
# A bare Linux account may lack both git and zsh. The mise conda backend
# provides isolated binaries without bootstrapping a whole Miniforge base.
plan_shell_tools() {
  user_git=0 user_zsh=0
  git_bin=git zsh_bin=zsh
  if [[ $os == Linux && $access == user ]]; then
    if { has repos || has git; } && ! available git; then
      requests+=(conda:git@latest)
      user_git=1
    fi
    if { has dotfiles || has zsh; } && ! available zsh; then
      requests+=(conda:zsh@latest)
      user_zsh=1
    fi
  fi
}

resolve_shell_tools() {
  if (( user_git )); then
    git_bin=$(MISE_OFFLINE=1 run_mise which git)
    [[ $git_bin == /* && -x $git_bin ]] || die 'Missing user-space git'
  fi
  if (( user_zsh )); then
    zsh_bin=$(MISE_OFFLINE=1 run_mise which zsh)
    [[ $zsh_bin == /* && -x $zsh_bin ]] || die 'Missing user-space zsh'
  fi
  if (( deferred_repos )); then
    deferred_repos=0
    shell_repos inspect_repo
  fi
}

# Keep existing clean checkouts in place. New ones fetch only the pinned
# commits, never a moving branch. Publish each only after validating it.
shell_repos() {
  local action=$1 base="$HOME/.oh-my-zsh"
  local plugins="$base/custom/plugins"
  "$action" "$base" https://github.com/ohmyzsh/ohmyzsh.git \
    85eb471f60886ff4344dc7ede65b247640ccb287 oh-my-zsh.sh
  "$action" "$plugins/zsh-autosuggestions" https://github.com/zsh-users/zsh-autosuggestions.git \
    85919cd1ffa7d2d5412f6d3fe437ebdbeeec4fc5 zsh-autosuggestions.zsh
  "$action" "$plugins/zsh-syntax-highlighting" https://github.com/zsh-users/zsh-syntax-highlighting.git \
    018091c7374aaa1ff5dd352e9c180fbe3dcdab28 zsh-syntax-highlighting.zsh
}

repo_git() (
  unset GIT_SSL_NO_VERIFY GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
  export GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0 GIT_ALLOW_PROTOCOL=https
  "$git_bin" -c core.hooksPath=/dev/null -c core.fsmonitor=false -c http.sslVerify=true "$@"
)

inspect_repo() {
  local path=$1 origin dirty
  safe_directory "$path"
  if ! exists "$path"; then
    (( !doctor )) || die "Missing checkout: $path"
    note "Fetch   ${path##*/}  ${3:0:10}"
    return 0
  fi
  [[ -d $path/.git && ! -L $path/.git ]] || die "Not a Git checkout: $path"
  if (( !deferred_repos )); then
    origin=$(repo_git -C "$path" config --local --no-includes --get-all remote.origin.url) ||
      die "Cannot check Git origin: $path"
    [[ ${origin%.git} == "${2%.git}" ]] || die "Unexpected Git origin: $path"
  fi
  [[ -r $path/$4 && -f $path/$4 && ! -L $path/$4 ]] || die "Incomplete checkout: $path"
  if (( deferred_repos )); then return 0; fi
  dirty=$(repo_git -C "$path" status --porcelain --untracked-files=no --ignore-submodules=all)
  [[ -z $dirty ]] || die "Preserve local Git changes first: $path"
  ok "Reuse   $path"
}

install_repo() {
  local path=$1 repo="$work/checkout"
  if exists "$path"; then return 0; fi
  safe_directory "$path"
  note "Fetch   ${path##*/}"
  repo_git init -q "$repo"
  repo_git -C "$repo" remote add origin "$2"
  repo_git -C "$repo" fetch -q --no-tags --depth 1 origin "$3"
  repo_git -C "$repo" checkout -q --detach "$3"
  [[ $(repo_git -C "$repo" rev-parse HEAD) == "$3" && -f $repo/$4 ]] ||
    die "Cannot verify checkout of $2"
  mkdir -p "${path%/*}"
  ! exists "$path" || die "Path appeared during install: $path"
  mv -n "$repo" "$path"
  [[ -f $path/$4 && ! -d $repo ]] || die "Could not publish $path"
}

managed_zshrc() {
  [[ -L $HOME/.zshrc && -r $HOME/.zshrc && $HOME/.zshrc -ef $ROOT/dotfiles/zshrc ]]
}

plan_zshrc() {
  local rc="$HOME/.zshrc"
  [[ -r $ROOT/dotfiles/zshrc && -r $ROOT/dotfiles/activate ]] || die 'Missing dotfiles/zshrc or dotfiles/activate'
  if managed_zshrc; then
    ok 'Managed ~/.zshrc'
  elif (( doctor )); then
    die "$HOME/.zshrc does not point to this checkout"
  elif exists "$rc"; then
    [[ $backup == 1 && ( -L $rc || -f $rc ) ]] ||
      die 'Conflict at ~/.zshrc. Inspect it, then use --backup-zshrc or --skip dotfiles.'
    note 'Backup  ~/.zshrc.before-init.*/.zshrc'
  fi
}

install_zshrc() {
  local rc="$HOME/.zshrc"
  "$zsh_bin" -fn "$ROOT/dotfiles/zshrc"
  "$zsh_bin" -fn "$ROOT/dotfiles/activate"
  if managed_zshrc; then return 0; fi
  if exists "$rc"; then
    plan_zshrc
    rc_backup=$(mktemp -d "$HOME/.zshrc.before-init.XXXXXXXX")/.zshrc
    mv "$rc" "$rc_backup"
    ok "Saved $rc_backup"
  fi
  if ! ln -s "$ROOT/dotfiles/zshrc" "$rc" || ! managed_zshrc; then
    die 'Cannot link ~/.zshrc'
  fi
  rc_backup=''
  ok 'Linked ~/.zshrc'
}
