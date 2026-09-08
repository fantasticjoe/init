#!/usr/bin/env bash
# init.sh - one-shot zsh / Oh My Zsh setup for a fresh machine.
#
# Designed to be run straight from a pipe:
#   curl -fsSL <raw-url>/init.sh | bash
# Prompts still work in that mode: stdin carries the script, so the script
# reads the user's answers from /dev/tty instead.
set -euo pipefail

# ---------------------------------------------------------------- terminal --

INTERACTIVE=0
TTY_IN=0
ASSUME_YES=0
DRY_RUN=0

if [[ -t 0 ]]; then
  INTERACTIVE=1
elif [[ -r /dev/tty ]] && { exec 3</dev/tty; } 2>/dev/null; then
  # Piped into bash (curl | bash) but a controlling terminal exists.
  INTERACTIVE=1
  TTY_IN=3
fi

C_BOLD=""
C_DIM=""
C_RED=""
C_GREEN=""
C_YELLOW=""
C_BLUE=""
C_RESET=""

setup_colors() {
  if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    C_BOLD=$'\033[1m'
    C_DIM=$'\033[2m'
    C_RED=$'\033[31m'
    C_GREEN=$'\033[32m'
    C_YELLOW=$'\033[33m'
    C_BLUE=$'\033[34m'
    C_RESET=$'\033[0m'
  fi
}
setup_colors

log() {
  echo "  $*"
}

info() {
  echo "${C_BLUE}::${C_RESET} $*"
}

warn() {
  echo "${C_YELLOW}!${C_RESET}  $*" >&2
}

err() {
  echo "${C_RED}x${C_RESET}  $*" >&2
}

# ----------------------------------------------------------------- cleanup --

# Anything registered here is removed when the script exits for any reason,
# including Ctrl-C, so an interrupted run leaves nothing behind.
TMP_FILES=()
PENDING_DIR=""

cleanup() {
  local f
  for f in ${TMP_FILES[@]+"${TMP_FILES[@]}"}; do
    [[ -n "$f" ]] && rm -f "$f"
  done
  TMP_FILES=()
  # Only ever set to a path this script is in the middle of creating.
  if [[ -n "$PENDING_DIR" && -d "$PENDING_DIR" ]]; then
    rm -rf "$PENDING_DIR"
    PENDING_DIR=""
  fi
}

on_interrupt() {
  echo
  warn "Interrupted; cleaning up..."
  cleanup
  exit 130
}

trap cleanup EXIT
trap on_interrupt INT
trap 'cleanup; exit 143' TERM

# Creates a temp file and registers it for cleanup. The path is returned in
# $TMP_FILE rather than on stdout: a $(make_temp ...) call would run in a
# subshell, so the registration would be lost and the exit trap would have
# nothing to clean up.
TMP_FILE=""
make_temp() {
  # Template ends in X's: portable across GNU and BSD mktemp.
  TMP_FILE="$(mktemp "${TMPDIR:-/tmp}/$1.XXXXXX")"
  TMP_FILES+=("$TMP_FILE")
}

drop_temp() {
  local keep=() f
  for f in ${TMP_FILES[@]+"${TMP_FILES[@]}"}; do
    [[ "$f" == "$1" ]] || keep+=("$f")
  done
  TMP_FILES=(${keep[@]+"${keep[@]}"})
  rm -f "$1"
}

# ------------------------------------------------------------------- utils --

need_cmd() {
  command -v "$1" >/dev/null 2>&1
}

# Download a URL to a file with curl or wget.
fetch() {
  local url="$1"
  local dest="$2"

  if need_cmd curl; then
    curl -fsSL "$url" -o "$dest" </dev/null
  elif need_cmd wget; then
    wget -qO "$dest" "$url" </dev/null
  else
    err "Neither curl nor wget found."
    return 1
  fi
}

# Run a command with the user's terminal on stdin. Needed for anything that
# prompts (sudo, chsh): under `curl | bash` our own stdin is the script.
run_tty() {
  if [[ "$INTERACTIVE" -eq 1 ]]; then
    "$@" <&"$TTY_IN"
  else
    "$@" </dev/null
  fi
}

ask() {
  # ask <prompt> -> echoes the raw reply
  local prompt="$1"
  local reply=""
  printf '%s' "$prompt" > /dev/tty 2>/dev/null || printf '%s' "$prompt"
  read -r reply <&"$TTY_IN" || reply=""
  # Terminals that send CRLF (and pasted input) would otherwise yield "2\r".
  echo "${reply%$'\r'}"
}

confirm() {
  local prompt="$1"
  local default_yes="${2:-1}"

  if [[ "$ASSUME_YES" -eq 1 || "$INTERACTIVE" -ne 1 ]]; then
    if [[ "$default_yes" -eq 1 ]]; then
      return 0
    fi
    return 1
  fi

  local suffix="${C_DIM}[Y/n]${C_RESET}"
  if [[ "$default_yes" -eq 0 ]]; then
    suffix="${C_DIM}[y/N]${C_RESET}"
  fi

  local reply
  while true; do
    reply="$(ask "$(printf '%s %s ' "$prompt" "$suffix")")"
    if [[ -z "$reply" ]]; then
      if [[ "$default_yes" -eq 1 ]]; then
        return 0
      fi
      return 1
    fi
    case "$reply" in
      [Yy]*) return 0 ;;
      [Nn]*) return 1 ;;
      *) echo "   Please answer y or n." ;;
    esac
  done
}

# ------------------------------------------------------------- step report --

STEP_NAMES=()
STEP_STATES=()
STEP_DETAILS=()
STEP_DETAIL=""
STEP_TOTAL=0
STEP_INDEX=0

record_step() {
  STEP_NAMES+=("$1")
  STEP_STATES+=("$2")
  STEP_DETAILS+=("${3:-}")
}

step_header() {
  STEP_INDEX=$((STEP_INDEX + 1))
  echo
  echo "${C_BOLD}[$STEP_INDEX/$STEP_TOTAL] $*${C_RESET}"
}

print_summary() {
  local i name state detail sym color
  local failed=0

  echo
  echo "${C_BOLD}Summary${C_RESET}"
  for i in "${!STEP_NAMES[@]}"; do
    name="${STEP_NAMES[$i]}"
    state="${STEP_STATES[$i]}"
    detail="${STEP_DETAILS[$i]}"
    case "$state" in
      ok)   sym="ok"; color="$C_GREEN" ;;
      skip) sym="--"; color="$C_DIM" ;;
      *)    sym="FAILED"; color="$C_RED"; failed=$((failed + 1)) ;;
    esac
    printf '  %s%-7s%s %-22s %s%s%s\n' \
      "$color" "$sym" "$C_RESET" "$name" "$C_DIM" "$detail" "$C_RESET"
  done

  echo
  if [[ "$failed" -gt 0 ]]; then
    warn "$failed step(s) failed. Everything else was applied."
    return 1
  fi
  return 0
}

# ---------------------------------------------------------------- privileges --

SUDO=""
IS_ROOT=0
IS_SUDOER=0

if [[ "$(id -u)" -eq 0 ]]; then
  IS_ROOT=1
fi

check_sudo() {
  local prompt="${1:-Sudo password may be required. Try sudo now?}"

  if [[ "$IS_ROOT" -eq 1 || "$IS_SUDOER" -eq 1 ]]; then
    return 0
  fi

  if ! need_cmd sudo; then
    warn "sudo not found; continuing without root privileges."
    return 1
  fi

  if sudo -n true 2>/dev/null; then
    IS_SUDOER=1
    SUDO="sudo"
    return 0
  fi

  if confirm "$prompt" 1; then
    if run_tty sudo -v; then
      IS_SUDOER=1
      SUDO="sudo"
      return 0
    fi
  fi

  warn "Not a sudoer or sudo authentication failed; continuing without root privileges."
  return 1
}

# ------------------------------------------------------------------- steps --

detect_pm() {
  if need_cmd apt-get; then
    echo "apt-get"
  elif need_cmd dnf; then
    echo "dnf"
  elif need_cmd yum; then
    echo "yum"
  elif need_cmd pacman; then
    echo "pacman"
  elif need_cmd apk; then
    echo "apk"
  elif need_cmd zypper; then
    echo "zypper"
  elif need_cmd pkg; then
    echo "pkg"
  elif need_cmd port; then
    echo "port"
  elif need_cmd brew; then
    echo "brew"
  else
    echo "none"
  fi
}

# Returns 0 installed, 1 failed, 2 skipped.
install_packages() {
  local pkgs=(zsh git curl wget ca-certificates)
  local pacman_full_upgrade="${1:-0}"
  local pm
  pm="$(detect_pm)"
  STEP_DETAIL="via $pm"

  # The CA bundle package is named differently on FreeBSD and MacPorts.
  case "$pm" in
    pkg) pkgs=(zsh git curl wget ca_root_nss) ;;
    port) pkgs=(zsh git curl wget curl-ca-bundle) ;;
  esac

  case "$pm" in
    apt-get|dnf|yum|pacman|apk|zypper|pkg|port)
      if [[ "$IS_ROOT" -eq 0 && "$IS_SUDOER" -eq 0 ]]; then
        warn "No root privileges; skipping package install."
        STEP_DETAIL="no root privileges"
        return 2
      fi
      ;;
  esac

  # Every package manager runs with stdin detached: under `curl | bash` a
  # child that reads stdin would eat the rest of the script.
  if [[ "$pm" == "apt-get" ]]; then
    # `env` (not a bare VAR=val prefix) so the assignment works both as root
    # ($SUDO empty) and through sudo. Hardened sudoers that whitelist only
    # apt-get may reject `env`; run the script as root there.
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get update -y </dev/null \
      && $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y "${pkgs[@]}" </dev/null
  elif [[ "$pm" == "dnf" ]]; then
    $SUDO dnf install -y "${pkgs[@]}" </dev/null
  elif [[ "$pm" == "yum" ]]; then
    $SUDO yum install -y "${pkgs[@]}" </dev/null
  elif [[ "$pm" == "pacman" ]]; then
    if [[ "$pacman_full_upgrade" -eq 1 ]]; then
      log "Arch/Manjaro: using pacman -Syu (full upgrade)."
      $SUDO pacman -Syu --noconfirm --needed "${pkgs[@]}" </dev/null
    else
      log "Arch/Manjaro: using pacman -Sy (no full upgrade)."
      $SUDO pacman -Sy --noconfirm --needed "${pkgs[@]}" </dev/null
    fi
  elif [[ "$pm" == "apk" ]]; then
    $SUDO apk add --no-cache "${pkgs[@]}" </dev/null
  elif [[ "$pm" == "zypper" ]]; then
    $SUDO zypper --non-interactive refresh </dev/null \
      && $SUDO zypper --non-interactive install -y "${pkgs[@]}" </dev/null
  elif [[ "$pm" == "pkg" ]]; then
    $SUDO pkg update -f </dev/null \
      && $SUDO pkg install -y "${pkgs[@]}" </dev/null
  elif [[ "$pm" == "port" ]]; then
    $SUDO port selfupdate </dev/null \
      && $SUDO port -N install "${pkgs[@]}" </dev/null
  elif [[ "$pm" == "brew" ]]; then
    if [[ "$IS_ROOT" -eq 1 ]]; then
      warn "Homebrew refuses to run as root; skipping package install."
      STEP_DETAIL="brew cannot run as root"
      return 2
    fi
    brew update </dev/null \
      && brew install "${pkgs[@]}" </dev/null
  else
    warn "No supported package manager found. Install zsh, git, curl, wget, ca-certificates manually."
    STEP_DETAIL="no supported package manager"
    return 2
  fi
}

install_ohmyzsh() {
  STEP_DETAIL=""
  if [[ -d "$HOME/.oh-my-zsh" ]]; then
    log "Oh My Zsh already installed."
    STEP_DETAIL="already installed"
    return 0
  fi

  if ! need_cmd git; then
    err "git is required to install Oh My Zsh."
    STEP_DETAIL="git missing"
    return 1
  fi

  log "Installing Oh My Zsh..."
  export RUNZSH=no
  export CHSH=no
  export KEEP_ZSHRC=yes

  # Download to a file first: `sh -c "$(curl ...)"` treats a failed download
  # (empty output) as success. The temp file is removed by the exit trap even
  # if the run is interrupted here.
  local installer
  make_temp ohmyzsh
  installer="$TMP_FILE"
  if ! fetch "https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh" "$installer"; then
    drop_temp "$installer"
    err "Failed to download the Oh My Zsh installer."
    STEP_DETAIL="download failed"
    return 1
  fi

  if ! sh "$installer" --unattended </dev/null; then
    drop_temp "$installer"
    err "The Oh My Zsh installer failed."
    STEP_DETAIL="installer failed"
    return 1
  fi
  drop_temp "$installer"

  if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
    err "Oh My Zsh install did not complete."
    STEP_DETAIL="install incomplete"
    return 1
  fi
}

install_miniforge() {
  local prefix="${MINIFORGE_PREFIX:-$HOME/miniforge3}"
  local os arch url installer
  local run_init="${1:-1}"
  STEP_DETAIL="$prefix"

  if [[ -x "$prefix/bin/conda" ]]; then
    log "Miniforge3 already installed at $prefix"
    STEP_DETAIL="already installed at $prefix"
    if [[ "$run_init" -eq 1 ]]; then
      log "Running conda init zsh..."
      if ! "$prefix/bin/conda" init zsh </dev/null; then
        err "conda init zsh failed."
        return 1
      fi
    fi
    return 0
  fi

  if [[ -d "$prefix" ]]; then
    err "$prefix exists but $prefix/bin/conda is missing (incomplete install?)."
    err "Remove it and re-run: rm -rf $prefix"
    STEP_DETAIL="incomplete install at $prefix"
    return 1
  fi

  case "$(uname -s)" in
    Linux) os="Linux" ;;
    Darwin) os="MacOSX" ;;
    *) err "Unsupported OS for Miniforge3."; STEP_DETAIL="unsupported OS"; return 1 ;;
  esac

  case "$(uname -m)" in
    x86_64|amd64|x64) arch="x86_64" ;;
    arm64) arch="arm64" ;;
    aarch64) arch="aarch64" ;;
    *) err "Unsupported CPU architecture for Miniforge3."; STEP_DETAIL="unsupported CPU"; return 1 ;;
  esac

  if [[ "$os" == "Linux" && "$arch" == "arm64" ]]; then
    arch="aarch64"
  elif [[ "$os" == "MacOSX" && "$arch" == "aarch64" ]]; then
    arch="arm64"
  fi

  url="https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-${os}-${arch}.sh"
  make_temp miniforge3
  installer="$TMP_FILE"

  log "Downloading Miniforge3 installer..."
  if ! fetch "$url" "$installer"; then
    drop_temp "$installer"
    err "Failed to download Miniforge3 installer."
    STEP_DETAIL="download failed"
    return 1
  fi

  log "Installing Miniforge3 to $prefix..."
  # If we are killed mid-install, the half-written prefix is removed.
  PENDING_DIR="$prefix"
  if ! bash "$installer" -b -p "$prefix" </dev/null; then
    PENDING_DIR=""
    drop_temp "$installer"
    rm -rf "$prefix"
    err "Miniforge3 installer failed."
    STEP_DETAIL="installer failed"
    return 1
  fi
  PENDING_DIR=""
  drop_temp "$installer"

  if [[ "$run_init" -eq 1 ]]; then
    log "Running conda init zsh..."
    if ! "$prefix/bin/conda" init zsh </dev/null; then
      err "conda init zsh failed."
      STEP_DETAIL="conda init failed"
      return 1
    fi
  else
    log "Miniforge3 installed. To enable conda: $prefix/bin/conda init zsh"
  fi
}

clone_plugin() {
  local name="$1"
  local repo="$2"
  local zsh_custom="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
  local target="$zsh_custom/plugins/$name"

  if [[ -d "$target/.git" ]]; then
    log "Plugin $name already installed."
    return 0
  fi

  if [[ -d "$target" ]]; then
    err "$target exists but is not a git clone (incomplete install?)."
    err "Remove it and re-run: rm -rf $target"
    return 1
  fi

  if ! need_cmd git; then
    err "git not found; cannot install plugin $name."
    return 1
  fi

  log "Installing plugin $name..."
  PENDING_DIR="$target"
  if ! git clone --quiet --depth=1 "$repo" "$target" </dev/null; then
    PENDING_DIR=""
    rm -rf "$target"
    return 1
  fi
  PENDING_DIR=""
}

# Replace every line matching `pattern` with `line`; a multi-line array value
# (an opening "(" without ")" on the matched line) is consumed through its
# closing ")". If nothing matches, insert `line` before the oh-my-zsh loading
# line ("source ..." or ". ...") so it takes effect (appending after it would
# be ignored); append if there is no such line. `file` must be a scratch copy,
# not the live ~/.zshrc.
upsert_zshrc_line() {
  local pattern="$1"
  local line="$2"
  local file="$3"
  local tmp
  make_temp zshrc-edit
  tmp="$TMP_FILE"

  if grep -q "$pattern" "$file"; then
    awk -v pat="$pattern" -v line="$line" '
      skip { if ($0 ~ /\)/) skip = 0; next }
      $0 ~ pat {
        print line
        if ($0 ~ /\(/ && $0 !~ /\)/) skip = 1
        next
      }
      { print }
    ' "$file" > "$tmp"
  else
    awk -v line="$line" '
      !done && /^[[:space:]]*(source|\.)[[:space:]].*oh-my-zsh\.sh/ { print line; done = 1 }
      { print }
      END { if (!done) print line }
    ' "$file" > "$tmp"
  fi

  cat "$tmp" > "$file"
  drop_temp "$tmp"
}

# Usage: update_zshrc [plugin ...]
# Always sets the theme; rewrites the plugins line only when at least one
# plugin name is passed, so an empty selection never wipes an existing list.
update_zshrc() {
  local zshrc="$HOME/.zshrc"
  local theme_line='ZSH_THEME="ys"'
  local plugins_line=""
  STEP_DETAIL=""

  if [[ "$#" -gt 0 ]]; then
    plugins_line="plugins=($*)"
  fi

  local created=0
  if [[ ! -f "$zshrc" ]]; then
    log "Creating $zshrc"
    if ! touch "$zshrc"; then
      err "Cannot create $zshrc"
      STEP_DETAIL="not writable"
      return 1
    fi
    created=1
  fi

  # Edit a scratch copy so the live file is only touched once, below.
  local work
  make_temp zshrc
  work="$TMP_FILE"
  cp "$zshrc" "$work"

  upsert_zshrc_line '^ZSH_THEME=' "$theme_line" "$work"
  if [[ -n "$plugins_line" ]]; then
    upsert_zshrc_line '^plugins=' "$plugins_line" "$work"
  fi

  if cmp -s "$zshrc" "$work"; then
    drop_temp "$work"
    log "$zshrc already up to date."
    STEP_DETAIL="already up to date"
    return 0
  fi

  # errexit is suppressed inside this function (the caller tests its status),
  # so every write below is checked explicitly: a failed backup must never be
  # followed by a modification of the real file.
  if [[ "$created" -eq 0 ]]; then
    local backup
    backup="$zshrc.bak.$(date +%Y%m%d%H%M%S)"
    if ! cp "$zshrc" "$backup"; then
      err "Failed to back up $zshrc; leaving it unchanged."
      drop_temp "$work"
      STEP_DETAIL="backup failed"
      return 1
    fi
    log "Backed up $zshrc to $backup"
    STEP_DETAIL="backup: $(basename "$backup")"
  fi

  if [[ -L "$zshrc" ]]; then
    # Symlinked ~/.zshrc (dotfile managers): write through the link to keep
    # it intact; the backup above covers the small non-atomic window.
    if ! cat "$work" > "$zshrc"; then
      err "Failed to write $zshrc"
      drop_temp "$work"
      STEP_DETAIL="write failed"
      return 1
    fi
    drop_temp "$work"
  else
    # Atomic swap in the same directory, preserving the file's mode.
    local swap="$zshrc.new.$$"
    TMP_FILES+=("$swap")
    if ! cp "$zshrc" "$swap" || ! cat "$work" > "$swap"; then
      err "Failed to stage the new $zshrc"
      drop_temp "$work"
      drop_temp "$swap"
      STEP_DETAIL="write failed"
      return 1
    fi
    drop_temp "$work"
    if ! mv -f "$swap" "$zshrc"; then
      err "Failed to replace $zshrc"
      drop_temp "$swap"
      STEP_DETAIL="write failed"
      return 1
    fi
    drop_temp "$swap"
  fi

  log "Updated $zshrc"
}

set_default_shell() {
  STEP_DETAIL=""
  if ! need_cmd zsh; then
    err "zsh not found; cannot set default shell."
    STEP_DETAIL="zsh not installed"
    return 1
  fi

  if ! need_cmd chsh; then
    warn "chsh not available; skipping default shell change."
    STEP_DETAIL="chsh not available"
    return 0
  fi

  local zsh_path user_name
  zsh_path="$(command -v zsh)"
  user_name="${USER:-$(id -un)}"

  if [[ "${SHELL:-}" == "$zsh_path" ]]; then
    log "zsh is already the default shell."
    STEP_DETAIL="already $zsh_path"
    return 0
  fi

  # chsh refuses shells that are not listed in /etc/shells.
  if [[ -f /etc/shells ]] && ! grep -Fqx "$zsh_path" /etc/shells; then
    if [[ "$IS_ROOT" -ne 1 && -z "$SUDO" ]]; then
      # Package install may have been skipped, so sudo was never probed.
      check_sudo "Sudo may be required to add $zsh_path to /etc/shells. Try sudo now?" || true
    fi
    if [[ "$IS_ROOT" -eq 1 ]]; then
      echo "$zsh_path" >> /etc/shells
    elif [[ -n "$SUDO" ]]; then
      echo "$zsh_path" | $SUDO tee -a /etc/shells >/dev/null \
        || warn "Failed to add $zsh_path to /etc/shells; chsh may fail."
    else
      warn "$zsh_path is not listed in /etc/shells; chsh may fail."
    fi
  fi

  # For non-root users chsh prompts for a password, which needs a terminal.
  if [[ "$IS_ROOT" -ne 1 && "$INTERACTIVE" -ne 1 ]]; then
    warn "Non-interactive session; skipping chsh. Run manually: chsh -s $zsh_path"
    STEP_DETAIL="run manually: chsh -s $zsh_path"
    return 0
  fi

  log "Setting default shell to $zsh_path for $user_name..."
  if ! run_tty chsh -s "$zsh_path" "$user_name"; then
    err "chsh failed; run manually: chsh -s $zsh_path"
    STEP_DETAIL="run manually: chsh -s $zsh_path"
    return 1
  fi
  STEP_DETAIL="$zsh_path"
}

# -------------------------------------------------------------------- main --

PLUGIN_NAMES=(git z zsh-autosuggestions conda-zsh-completion extract zsh-syntax-highlighting)
# Empty repo = plugin bundled with oh-my-zsh. zsh-syntax-highlighting must
# stay last in the plugins list to avoid rendering issues.
PLUGIN_REPOS=(
  ""
  ""
  "https://github.com/zsh-users/zsh-autosuggestions.git"
  "https://github.com/conda-incubator/conda-zsh-completion.git"
  ""
  "https://github.com/zsh-users/zsh-syntax-highlighting.git"
)

usage() {
  cat <<'EOF'
init.sh - set up zsh, Oh My Zsh, plugins and (optionally) Miniforge3.

Usage:
  ./init.sh [options]
  curl -fsSL <url>/init.sh | bash
  curl -fsSL <url>/init.sh | bash -s -- --yes

Options:
  -y, --yes          Accept every default; never prompt.
  -n, --dry-run      Show what would be done, change nothing.
      --miniforge    Install Miniforge3 (off by default).
      --no-miniforge Do not install Miniforge3.
      --no-packages  Skip the system package install.
      --no-omz       Skip the Oh My Zsh install.
      --no-plugins   Skip the plugin install.
      --no-zshrc     Do not touch ~/.zshrc.
      --no-chsh      Do not change the default shell.
      --no-conda-init  Skip 'conda init zsh' after installing Miniforge3.
      --full-upgrade Arch/Manjaro: use 'pacman -Syu' instead of 'pacman -Sy'.
      --no-color     Disable colored output.
  -h, --help         Show this help.

Environment (non-interactive runs):
  MINIFORGE_INSTALL=1     same as --miniforge
  MINIFORGE_CONDA_INIT=0  same as --no-conda-init
  MINIFORGE_PREFIX=path   install prefix (default: ~/miniforge3)
  PACMAN_FULL_UPGRADE=1   same as --full-upgrade
  NO_COLOR=1              same as --no-color

Piping the script into bash keeps prompts working: answers are read from
/dev/tty. With no terminal at all (CI), every step takes its default.
EOF
}

main() {
  local do_install_pkgs=1
  local do_install_omz=1
  local do_install_miniforge=0
  local do_install_plugins=1
  local do_update_zshrc=1
  local do_set_shell=1
  local do_conda_init=1
  local pacman_full_upgrade=0
  local miniforge_explicit=0
  local plugins_skip_reason="not selected"
  local zshrc_skip_reason="not selected"
  local selected_plugins=()

  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      -y|--yes) ASSUME_YES=1 ;;
      -n|--dry-run) DRY_RUN=1 ;;
      --miniforge) do_install_miniforge=1; miniforge_explicit=1 ;;
      --no-miniforge) do_install_miniforge=0; miniforge_explicit=1 ;;
      --no-packages) do_install_pkgs=0 ;;
      --no-omz) do_install_omz=0 ;;
      --no-plugins) do_install_plugins=0 ;;
      --no-zshrc) do_update_zshrc=0 ;;
      --no-chsh) do_set_shell=0 ;;
      --no-conda-init) do_conda_init=0 ;;
      --full-upgrade) pacman_full_upgrade=1 ;;
      --no-color) NO_COLOR=1; setup_colors ;;
      -h|--help) usage; return 0 ;;
      *) err "Unknown option: $1"; echo; usage; return 2 ;;
    esac
    shift
  done

  if [[ "${MINIFORGE_INSTALL:-0}" == "1" && "$miniforge_explicit" -eq 0 ]]; then
    do_install_miniforge=1
  fi
  if [[ "${MINIFORGE_CONDA_INIT:-1}" == "0" ]]; then
    do_conda_init=0
  fi
  if [[ "${PACMAN_FULL_UPGRADE:-0}" == "1" ]]; then
    pacman_full_upgrade=1
  fi

  echo "${C_BOLD}zsh / Oh My Zsh setup${C_RESET}"
  echo "${C_DIM}$(uname -s) $(uname -m) - package manager: $(detect_pm)${C_RESET}"

  local plugin_choice_all=1

  if [[ "$INTERACTIVE" -eq 1 && "$ASSUME_YES" -ne 1 && "$DRY_RUN" -ne 1 ]]; then
    echo
    echo "  ${C_BOLD}1)${C_RESET} Quick setup   ${C_DIM}recommended defaults${C_RESET}"
    echo "  ${C_BOLD}2)${C_RESET} Custom        ${C_DIM}choose each step${C_RESET}"
    echo "  ${C_BOLD}3)${C_RESET} Quit"
    echo
    local choice
    choice="$(ask "$(printf 'Choice %s[1]%s ' "$C_DIM" "$C_RESET")")"
    case "${choice:-1}" in
      2)
        echo
        confirm "Install system packages (zsh/git/curl/wget/ca-certificates)?" 1 || do_install_pkgs=0
        if [[ "$do_install_pkgs" -eq 1 && "$(detect_pm)" == "pacman" ]]; then
          confirm "Arch/Manjaro: run full upgrade with pacman -Syu?" 0 && pacman_full_upgrade=1
        fi
        confirm "Install Oh My Zsh?" 1 || do_install_omz=0
        confirm "Install Miniforge3?" 0 && do_install_miniforge=1
        if [[ "$do_install_miniforge" -eq 1 ]]; then
          confirm "Run 'conda init zsh' after install?" 1 || do_conda_init=0
        fi
        if confirm "Install Zsh plugins?" 1; then
          confirm "Use the recommended plugin set (${PLUGIN_NAMES[*]})?" 1 || plugin_choice_all=0
        else
          do_install_plugins=0
        fi
        confirm "Update ~/.zshrc (theme/plugins)?" 1 || do_update_zshrc=0
        confirm "Set zsh as default shell?" 1 || do_set_shell=0
        ;;
      3)
        echo "Nothing was changed."
        return 0
        ;;
      *) : ;;  # quick setup: keep defaults
    esac
  fi

  # ------------------------------------------------------------- the plan --

  echo
  echo "${C_BOLD}Plan${C_RESET}"
  [[ "$do_install_pkgs" -eq 1 ]] && log "install packages: zsh git curl wget ca-certificates"
  [[ "$do_install_omz" -eq 1 ]] && log "install Oh My Zsh"
  [[ "$do_install_miniforge" -eq 1 ]] && log "install Miniforge3 -> ${MINIFORGE_PREFIX:-$HOME/miniforge3}"
  [[ "$do_install_plugins" -eq 1 ]] && log "install plugins"
  [[ "$do_update_zshrc" -eq 1 ]] && log "update ~/.zshrc (theme ys + plugins)"
  [[ "$do_set_shell" -eq 1 ]] && log "set zsh as the default shell"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo
    info "Dry run: nothing was changed."
    return 0
  fi

  if [[ "$INTERACTIVE" -eq 1 && "$ASSUME_YES" -ne 1 ]]; then
    echo
    confirm "Proceed?" 1 || { echo "Nothing was changed."; return 0; }
  fi

  STEP_TOTAL=$((do_install_pkgs + do_install_omz + do_install_miniforge \
    + do_install_plugins + do_update_zshrc + do_set_shell))

  # -------------------------------------------------------------- execute --

  local rc

  if [[ "$do_install_pkgs" -eq 1 ]]; then
    step_header "System packages"
    check_sudo "Sudo password may be required for package install. Try sudo now?" || true
    rc=0
    install_packages "$pacman_full_upgrade" || rc=$?
    case "$rc" in
      0) record_step "System packages" ok "$STEP_DETAIL" ;;
      2) record_step "System packages" skip "$STEP_DETAIL" ;;
      *) record_step "System packages" fail "$STEP_DETAIL" ;;
    esac
  else
    record_step "System packages" skip "not selected"
  fi

  if [[ "$do_install_omz" -eq 1 ]]; then
    step_header "Oh My Zsh"
    if install_ohmyzsh; then
      record_step "Oh My Zsh" ok "$STEP_DETAIL"
    else
      record_step "Oh My Zsh" fail "$STEP_DETAIL"
    fi
  else
    record_step "Oh My Zsh" skip "not selected"
  fi

  if [[ "$do_install_miniforge" -eq 1 ]]; then
    step_header "Miniforge3"
    if install_miniforge "$do_conda_init"; then
      record_step "Miniforge3" ok "$STEP_DETAIL"
    else
      record_step "Miniforge3" fail "$STEP_DETAIL"
    fi
  else
    record_step "Miniforge3" skip "not selected"
  fi

  # Plugins and the theme/plugins lines only mean something with Oh My Zsh
  # present: declining it (or its install failing) must not leave orphan
  # plugin clones or inert .zshrc lines behind.
  if [[ ! -d "${ZSH:-$HOME/.oh-my-zsh}" ]]; then
    if [[ "$do_install_plugins" -eq 1 ]]; then
      warn "Oh My Zsh is not installed; skipping plugins."
      do_install_plugins=0
      STEP_TOTAL=$((STEP_TOTAL - 1))
      plugins_skip_reason="Oh My Zsh not installed"
    fi
    if [[ "$do_update_zshrc" -eq 1 ]]; then
      warn "Oh My Zsh is not installed; skipping the ~/.zshrc update."
      do_update_zshrc=0
      STEP_TOTAL=$((STEP_TOTAL - 1))
      zshrc_skip_reason="Oh My Zsh not installed"
    fi
  fi

  if [[ "$do_install_plugins" -eq 1 ]]; then
    step_header "Plugins"
    local i name repo failed=0
    for i in "${!PLUGIN_NAMES[@]}"; do
      name="${PLUGIN_NAMES[$i]}"
      repo="${PLUGIN_REPOS[$i]}"

      if [[ "$plugin_choice_all" -ne 1 ]]; then
        confirm "  Enable plugin: $name ?" 1 || continue
      fi

      # Only enable a cloned plugin in .zshrc if the clone succeeded,
      # otherwise zsh warns about a missing plugin on every startup.
      if [[ -n "$repo" ]]; then
        if ! clone_plugin "$name" "$repo"; then
          err "Failed to install plugin $name; skipping it."
          failed=$((failed + 1))
          continue
        fi
      fi
      selected_plugins+=("$name")
    done

    if [[ -z "${selected_plugins[*]:-}" ]]; then
      record_step "Plugins" skip "none selected"
    elif [[ "$failed" -gt 0 ]]; then
      record_step "Plugins" fail "${#selected_plugins[@]} ok, $failed failed"
    else
      record_step "Plugins" ok "${#selected_plugins[@]} plugins"
    fi
  else
    record_step "Plugins" skip "$plugins_skip_reason"
  fi

  if [[ "$do_update_zshrc" -eq 1 ]]; then
    step_header "~/.zshrc"
    if update_zshrc ${selected_plugins[@]+"${selected_plugins[@]}"}; then
      record_step "~/.zshrc" ok "$STEP_DETAIL"
    else
      record_step "~/.zshrc" fail "$STEP_DETAIL"
    fi
  else
    record_step "~/.zshrc" skip "$zshrc_skip_reason"
  fi

  if [[ "$do_set_shell" -eq 1 ]]; then
    step_header "Default shell"
    if set_default_shell; then
      record_step "Default shell" ok "$STEP_DETAIL"
    else
      record_step "Default shell" fail "$STEP_DETAIL"
    fi
  else
    record_step "Default shell" skip "not selected"
  fi

  local status=0
  print_summary || status=1

  info "Done. Open a new terminal or run: ${C_BOLD}exec zsh${C_RESET}"
  return "$status"
}

# Allow sourcing the script (e.g. in tests) without running main. BASH_SOURCE
# is empty when the script is piped into bash (curl | bash), hence the default.
if [[ "${BASH_SOURCE[0]:-$0}" == "$0" ]]; then
  main "$@"
fi
