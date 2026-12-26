# shellcheck shell=bash
# Build a single-tool fragment in memory. Only catalog entries and the
# built-in conda:git/conda:zsh requests reach this function.
tool_fragment() {
  local key=${1%@*}
  fragment_file="$fragments/init-${key#*:}.toml"
  if [[ $key == conda:* ]]; then key="\"$key\""; fi
  printf -v fragment_text '# fantasticjoe/init\n[tools]\n%s = "%s"' "$key" "${1#*@}"
}

plan_tools() {
  local request
  mise_bin=$(type -P mise || true)
  if [[ -z $mise_bin && -x $HOME/.local/bin/mise && -f $HOME/.local/bin/mise ]]; then
    mise_bin="$HOME/.local/bin/mise"
  fi
  if [[ -z $mise_bin ]]; then
    (( !doctor )) || die 'mise missing'
    safe_directory "$HOME/.local/bin"
    ! exists "$HOME/.local/bin/mise" || die 'Inspect existing ~/.local/bin/mise'
    need_fetch=1 need_archive=1
    note "Install mise $MISE_RELEASE → ~/.local/bin/mise  ·  SHA-256"
  else
    [[ $mise_bin == /* && -f $mise_bin ]] || die 'mise must resolve to an absolute executable path'
    note "Reuse   $mise_bin"
  fi

  (( ${#requests[@]} )) || return 0
  fragments="${MISE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mise}/conf.d"
  safe_directory "$fragments"
  note "Config  $fragments/init-<tool>.toml"
  for request in "${requests[@]}"; do
    tool_fragment "$request"
    if exists "$fragment_file"; then
      [[ -f $fragment_file && ! -L $fragment_file && -O $fragment_file &&
         $(<"$fragment_file") == "$fragment_text" ]] || die "Conflicting configuration: $fragment_file"
    fi
  done
}

# Load global settings without inheriting a project from either the caller's
# directory or HOME. Never auto-trust a project to get past a prompt.
run_mise() (
  cd / || exit 1
  export MISE_AUTO_INSTALL=false MISE_NOT_FOUND_AUTO_INSTALL=false
  export MISE_SYSTEM_PACKAGES_SUDO=false MISE_COLOR=0
  "$mise_bin" "$@"
)

# At most two offline queries per batch. The first and last fields are the tool name
# and request. Paths and version descriptions in the middle may contain spaces.
scan_tools() {
  local rows bins='' bins_loaded=0 request name fields
  local tools=' ' defaults=' ' active=' '
  # Include missing versions so a configured but uninstalled default still
  # prevents a conflicting install. A missing version never satisfies doctor.
  rows=$(MISE_OFFLINE=1 run_mise ls --global --current --no-header --no-truncate)
  while read -r name fields; do
    [[ -n $name ]] || continue
    request="$name@${fields##* }"
    tools+="$name "
    defaults+="$request "
    if [[ $fields != *' (missing) '* ]]; then active+="$request "; fi
  done <<< "$rows"
  pending=()
  for request in "${requests[@]}"; do
    name=${request%@*}
    if [[ $active != *" $request "* ]]; then
      if [[ $tools == *" $name "* && $defaults != *" $request "* ]]; then
        die "Different mise default for $request. Inspect mise config ls and mise ls --global."
      fi
      pending+=("$request")
      continue
    fi
    if (( !bins_loaded )); then
      bins=$(MISE_OFFLINE=1 run_mise bin-paths --bin-names)
      bins_loaded=1
    fi
    case "$name" in
      python) name=python3 ;;
      rust) name=rustc ;;
      ripgrep) name=rg ;;
      conda:*) name=${name#*:} ;;
    esac
    if [[ $'\n'$bins$'\n' != *$'\n'"$name"$'\n'* ]]; then pending+=("$request"); fi
  done
}

verify_active() {
  (( !${#pending[@]} )) || die "Missing active tools: ${pending[*]}. Inspect mise config ls and mise ls --global."
  ok "Active tools · ${requests[*]}"
}

check_tools() {
  if (( ${#requests[@]} )); then
    scan_tools
    verify_active
  else
    MISE_OFFLINE=1 run_mise --version
  fi
}

install_tools() {
  local request
  if [[ -z $mise_bin ]]; then
    fetch_verified mise "$work/mise.tar.gz"
    tar -xzf "$work/mise.tar.gz" -C "$work" mise/bin/mise
    chmod 755 "$work/mise/bin/mise"
    mkdir -p "$HOME/.local/bin"
    mise_bin="$HOME/.local/bin/mise"
    ln "$work/mise/bin/mise" "$mise_bin"
  fi
  if (( !${#requests[@]} )); then
    MISE_OFFLINE=1 run_mise --version
    return 0
  fi
  scan_tools
  if (( ${#pending[@]} )); then
    note 'Installing first. Global activation follows a successful batch.'
    run_mise install --jobs "$jobs" "${pending[@]}"
    mkdir -p "$fragments"
    for request in "${pending[@]}"; do
      tool_fragment "$request"
      if ! exists "$fragment_file"; then
        printf '%s\n' "$fragment_text" > "$work/${fragment_file##*/}"
        ln "$work/${fragment_file##*/}" "$fragment_file"
      fi
    done
    scan_tools
  fi
  verify_active
}
