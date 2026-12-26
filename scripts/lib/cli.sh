# shellcheck shell=bash
# Plain text over a pipe. Keep the same layout for legacy SSH terminals.
accent='' bold='' green='' red='' reset=''
if [[ -t 1 && ${TERM:-dumb} != dumb && -z ${NO_COLOR+x} ]]; then
  accent=$'\033[36m' bold=$'\033[1m' green=$'\033[32m' red=$'\033[31m' reset=$'\033[0m'
fi

note() { printf '  %s%s%s\n' "$accent" "$*" "$reset"; }
ok()   { printf '  %s✓%s %s\n' "$green" "$reset" "$*"; }
warn() { printf '  %s!%s %s\n' "$red" "$reset" "$*" >&2; }
die()  { warn "$*"; exit 1; }
usage_error() { warn "$*  (./init.sh --help)"; exit 2; }

header() {
  printf '\n  %s%sinit%s  /  %s %s  ·  %s\n\n' "$bold" "$accent" "$reset" "$os" "$arch" "$access"
}

# The tools block deliberately uses a restricted, one-line TOML format.
# Never evaluate the config as shell or accept backend names from arguments.
load_catalog() {
  local line section='' pattern='^([a-z][a-z0-9_-]*) = "([a-zA-Z0-9.-]+)"$'
  tool_names='' catalog=''
  while IFS= read -r line || [[ -n $line ]]; do
    case "$line" in
      '['*']') section=$line; continue ;;
      ''|'#'*) continue ;;
    esac
    [[ $section == '[tools]' ]] || continue
    [[ $line =~ $pattern ]] || die 'Unsupported mise.toml [tools] entry'
    tool_names="${tool_names:+$tool_names }${BASH_REMATCH[1]}"
    catalog="${catalog:+$catalog }${BASH_REMATCH[1]}@${BASH_REMATCH[2]}"
  done < "$ROOT/mise.toml"
  [[ -n $catalog ]] || die 'Empty mise.toml [tools]'
}

has() { [[ " $selected " == *" $1 "* ]]; }

show_catalog() {
  printf '  %sServer setup  /  选择环境%s\n\n' "$bold" "$reset"
  printf '  %s%-13s%s %s\n' \
    "$accent" '1  runtime' "$reset" 'Python 3.13 · uv · Node.js LTS' \
    "$accent" '2  dev'     "$reset" 'runtime + Go · Rust · CLI' \
    "$accent" '3  cli'     "$reset" 'jq · yq · ripgrep · fd · fzf · bat' \
    "$accent" '4  shell'   "$reset" 'Zsh · Oh My Zsh · plugins · ~/.zshrc' \
    "$accent" '5  science' "$reset" 'Miniforge · Conda completion · uv' \
    "$accent" '6  full'    "$reset" 'dev + shell + science'
  printf '\n  %sCustom  /  自选%s\n  %s\n  %s\n\n' "$bold" "$reset" "$tool_names" \
    'mise · tools · git · zsh · native · packages · repos · dotfiles · conda (task)'
}

help_text() {
  printf '\n  ./init.sh [--profile NAME,... | --only ITEM,...] [options]\n\n'
  show_catalog
  cat <<'HELP'
  -p, --profile LIST   Combine profiles (default full outside the wizard)
      --only LIST      Choose individual tools, stages or profiles
      --skip LIST      Exclude items from the selection
  -n, --dry-run        Local plan only, no network, changes or prompts
      --doctor         Check the selection without installing
      --sudo           Allow sudo for missing Linux prerequisites
      --allow-root     Explicitly permit running as a root login
      --no-sudo        Never request elevated access (default)
      --backup-zshrc   Preserve existing ~/.zshrc before linking
  -j, --jobs N         Parallel mise installs, 1..16 (default 4)
  -y, --yes            Apply without the final prompt
      --list           Show profiles and components
  -h, --help           Show this guide

  ./init.sh --profile dev,shell --skip rust --dry-run
  ./init.sh --only python,uv --yes
HELP
}

parse_options() {
  dry_run=0 doctor=0 yes=0 backup=0 jobs=4 allow_root=0
  access='' profiles='' only='' skip=''
  os=$(uname -s)
  arch=$(uname -m)
  while (( $# )); do
    case "$1" in
      -h|--help) help_text; exit 0 ;;
      --list) show_catalog; exit 0 ;;
      --dry-run|-n) dry_run=1 ;;
      --doctor) doctor=1 ;;
      --yes|-y) yes=1 ;;
      --backup-zshrc) backup=1 ;;
      --allow-root) allow_root=1 ;;
      --sudo|--no-sudo)
        local mode=user
        if [[ $1 == --sudo ]]; then mode=sudo; fi
        [[ -z $access || $mode == "$access" ]] || usage_error 'Conflicting sudo options'
        access=$mode ;;
      -p|--profile|--only|--skip|-j|--jobs)
        [[ -n ${2:-} && $2 != -* ]] || usage_error "$1 needs a value"
        case "$1" in
          -p|--profile) profiles="${profiles:+$profiles,}$2" ;;
          --only) only="${only:+$only,}$2" ;;
          --skip) skip="${skip:+$skip,}$2" ;;
          -j|--jobs) jobs=$2 ;;
        esac
        shift ;;
      *) usage_error 'Unknown option' ;;
    esac
    shift
  done
  [[ $jobs =~ ^([1-9]|1[0-6])$ ]] || usage_error 'Expected --jobs 1..16'
  [[ -z $profiles || -z $only ]] || usage_error 'Choose --profile or --only'
  if (( doctor && (yes || dry_run || backup) )); then usage_error 'Conflicting --doctor options'; fi
  if (( doctor )) && [[ $access == sudo ]]; then usage_error 'Doctor never uses sudo'; fi
}

wizard() {
  local input
  show_catalog
  printf '  %s›%s 组合编号或名称 / choose (1,3 or python,uv · q quit)  ' "$accent" "$reset"
  IFS= read -r input || exit 0
  case "$input" in q|Q|'') note 'Cancelled'; exit 0 ;; esac
  local -a words
  IFS=' ,' read -r -a words <<< "${input//,/ }"
  local IFS=,
  only="${words[*]-}"
  [[ -n $only ]] || exit 0
}

# All expansions are literals or validated tool names. One canonical order
# makes the plan and the installer independent of CLI argument order.
expand_items() {
  local input=$1 item cli='jq yq ripgrep fd fzf bat' runtime='python uv node'
  [[ $input =~ ^[a-z0-9_-]+(,[a-z0-9_-]+)*$ ]] || usage_error 'Invalid list'
  expanded=''
  for item in ${input//,/ }; do
    case "$item" in
      runtime|1) expanded+=" $runtime" ;;
      dev|2) expanded+=" $runtime go rust $cli" ;;
      cli|3) expanded+=" $cli" ;;
      shell|4) expanded+=' repos dotfiles' ;;
      science|5) expanded+=' conda uv' ;;
      full|6) expanded+=" $tool_names repos dotfiles conda" ;;
      *)
        [[ $2 != profiles ]] || usage_error "Unknown profile '$item'"
        case "$item" in
          tools) expanded+=" $tool_names" ;;
          task) expanded+=' conda' ;;
          mise|git|zsh|native|packages|repos|dotfiles|conda) expanded+=" $item" ;;
          *) [[ " $tool_names " == *" $item "* ]] || usage_error "Unknown component '$item'"
             expanded+=" $item" ;;
        esac ;;
    esac
  done
}

select_components() {
  local entry included excluded=''
  if [[ -z $profiles$only$skip && -t 0 && -t 1 ]] && (( !dry_run && !yes && !doctor )); then
    wizard
  fi
  access=${access:-user}
  if [[ -n $only ]]; then expand_items "$only" items; else expand_items "${profiles:-full}" profiles; fi
  included="$expanded "
  if [[ -n $skip ]]; then expand_items "$skip" items; excluded="$expanded "; fi
  selected=''
  for entry in packages native git zsh repos dotfiles conda mise $tool_names; do
    if [[ $included == *" $entry "* && $excluded != *" $entry "* ]]; then
      selected="${selected:+$selected }$entry"
    fi
  done
  [[ -n $selected ]] || usage_error 'Nothing selected'
  requests=()
  for entry in $catalog; do
    if has "${entry%@*}"; then requests+=("$entry"); fi
  done
  if [[ $excluded == *' git '* ]] && { has repos || has packages; } && ! available git; then
    usage_error 'Git is required by repos and packages'
  fi
  if [[ $excluded == *' zsh '* ]] && { has dotfiles || has packages; } && ! available zsh; then
    usage_error 'Zsh is required by dotfiles and packages'
  fi
  plan_shell_tools
  if (( ${#requests[@]} )); then
    [[ $excluded != *' mise '* ]] || usage_error 'Selected tools require mise'
    has mise || selected+=" mise"
  fi
  if (( backup )) && ! has dotfiles; then usage_error '--backup-zshrc requires dotfiles'; fi
}

show_selection() {
  local line='Tools   ' item
  printf '  %sPlan%s    %s\n' "$bold" "$reset" "$selected"
  step_count=1
  step_index=0
  for item in mise conda repos dotfiles; do
    if has "$item"; then step_count=$((step_count + 1)); fi
  done
  if (( ${#requests[@]} )); then
    for item in "${requests[@]}"; do
      if (( ${#line} + ${#item} > 70 )); then note "$line"; line='        '; fi
      line+="$item "
    done
    note "$line"
    note "Batch   jobs=$jobs"
  fi
  if has repos; then note 'Shell   ~/.oh-my-zsh + 2 plugins'; fi
  if has dotfiles; then note 'Link    ~/.zshrc → dotfiles/zshrc'; fi
  if has conda; then note 'Conda   ~/miniforge3 · base off · Zsh completion'; fi
}

confirm() {
  local answer
  if (( yes )); then return; fi
  [[ -t 0 && -t 1 ]] || usage_error 'Review --dry-run, then pass --yes to apply without a TTY'
  printf '\n  %s›%s 确认安装 / Apply this plan? [y/N] ' "$accent" "$reset"
  IFS= read -r answer || answer=''
  case "$answer" in y|Y|yes|YES) ;; *) note 'Cancelled · no changes'; exit 0 ;; esac
}
