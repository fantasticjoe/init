# shellcheck shell=bash
exists() { [[ -e $1 || -L $1 ]]; }
available() { type -P "$1" >/dev/null 2>&1; }

check_platform() {
  case "$os:$arch" in
    Linux:x86_64|Linux:amd64|Linux:x64) platform=linux-x64 ;;
    Linux:aarch64|Linux:arm64) platform=linux-arm64 ;;
    Darwin:x86_64|Darwin:amd64|Darwin:x64) platform=macos-x64 ;;
    Darwin:arm64|Darwin:aarch64) platform=macos-arm64 ;;
    *) die "Unsupported host $os/$arch" ;;
  esac
  # musl's ldd prints the libc name to stderr and exits nonzero on --version.
  if [[ $os == Linux ]] && available ldd; then
    local libc
    libc=$(LC_ALL=C ldd --version 2>&1) || :
    [[ $libc != *'musl libc'* ]] || die 'Unsupported host: Linux with musl. Use a glibc distribution.'
  fi
}

check_home() {
  [[ ${HOME:-} == /* && $HOME != / && $HOME != *:* && $HOME != *[[:cntrl:]]* &&
     -d $HOME && -O $HOME ]] || die 'HOME must be an absolute directory owned by the current account'
  if (( !dry_run && !doctor )) && [[ ! -w $HOME ]]; then die 'HOME is not writable'; fi
  if [[ $EUID == 0 && -n ${SUDO_USER:-} ]]; then
    die 'Run ./init.sh as your own account. Use --sudo only for system packages.'
  fi
  if [[ $EUID == 0 ]]; then
    warn 'Running as root. User tools will run as root and belong to this HOME.'
    if (( !dry_run && !doctor && !allow_root )); then die 'Use a normal account or explicitly pass --allow-root'; fi
  fi
}

# Only fixed package names enter this list. A runtime does not depend on Zsh.
require_cmd() {
  if ! available "$1"; then missing+=("${2:-$1}"); fi
}

inspect_host() {
  missing=()
  if (( !user_git )) && { has packages || has repos || has git; }; then require_cmd git; fi
  if (( !user_zsh )) && { has packages || has dotfiles || has zsh; }; then require_cmd zsh; fi
  if has native; then
    require_cmd cc gcc
    require_cmd c++ g++
    require_cmd make
    require_cmd pkg-config
  fi
  if (( !doctor )); then
    if has packages || { (( need_fetch )) && ! available wget; }; then require_cmd curl; fi
    if (( need_fetch )) && ! available sha256sum && ! available shasum; then
      die 'Missing sha256sum or shasum. Cannot verify downloads.'
    fi
    if (( need_archive )); then require_cmd tar; require_cmd gzip; fi
  elif has packages; then require_cmd curl; fi
  if [[ $os == Linux ]] && { has packages || has repos || (( need_fetch )); }; then
    if [[ ! -s /etc/ssl/certs/ca-certificates.crt && ! -s /etc/pki/tls/certs/ca-bundle.crt &&
          ! -s /etc/ssl/cert.pem && ! -s ${SSL_CERT_FILE:-} && ! -s ${CURL_CA_BUNDLE:-} ]]; then
      missing+=(ca-certificates)
    fi
  fi
}

plan_packages() {
  inspect_host
  if (( !${#missing[@]} )); then ok 'Host prerequisites'; return; fi
  if [[ $os != Linux || $access != sudo ]]; then
    warn "Missing: ${missing[*]}"
    [[ $os != Linux ]] || warn 'Use --sudo if authorized, ask an administrator, or select fewer components.'
    die 'Host prerequisites unavailable'
  fi

  local manager
  for manager in apt-get dnf pacman; do
    if available "$manager"; then break; fi
  done
  available "$manager" || die 'No supported package manager (apt-get, dnf, pacman)'
  package_manager="/usr/bin/$manager"
  local package
  packages=()
  for package in "${missing[@]}"; do
    case "$manager:$package" in
      apt-get:gcc|apt-get:g++|apt-get:make) package=build-essential ;;
      dnf:g++) package=gcc-c++ ;;
      dnf:pkg-config) package=pkgconf-pkg-config ;;
      pacman:gcc|pacman:g++|pacman:make) package='base-devel' ;;
      pacman:pkg-config) package=pkgconf ;;
    esac
    if [[ " ${packages[*]-} " != *" $package "* ]]; then packages+=("$package"); fi
  done
  note "System  $package_manager · ${packages[*]}"
  if [[ $manager == apt-get ]]; then note '        Refresh apt indexes before installing'; fi
}

install_packages() {
  (( ${#missing[@]} )) || return 0
  local -a run
  [[ -x $package_manager ]] || die "Expected $package_manager"
  if [[ $EUID == 0 ]]; then
    run=("$package_manager")
  else
    [[ -x /usr/bin/sudo ]] || die 'sudo unavailable. Ask an administrator for the listed packages.'
    if [[ -t 0 && -t 1 ]]; then run=(/usr/bin/sudo -- "$package_manager")
    else run=(/usr/bin/sudo -n -- "$package_manager"); fi
  fi
  # Neither PATH, user-supplied arguments nor a shell command select the
  # privileged executable. Keep downloads, Git and all home writes unprivileged.
  case "$package_manager" in
    /usr/bin/apt-get)
      "${run[@]}" -o APT::Update::Error-Mode=any update
      "${run[@]}" install --no-install-recommends --no-remove -y "${packages[@]}" ;;
    /usr/bin/dnf) "${run[@]}" install -y "${packages[@]}" ;;
    /usr/bin/pacman) "${run[@]}" -S --needed --noconfirm "${packages[@]}" ;;
    *) die 'Unsupported package manager' ;;
  esac
  hash -r
  inspect_host
  (( !${#missing[@]} )) || die "Still missing: ${missing[*]}"
}

cleanup() {
  local status=$?
  trap - EXIT
  trap '' INT TERM HUP
  if [[ -n $rc_backup ]] && exists "$rc_backup" && ! exists "$HOME/.zshrc"; then
    mv -n "$rc_backup" "$HOME/.zshrc" || warn "Restore $rc_backup manually"
  fi
  if [[ $work == "$HOME"/.init.???????? ]]; then rm -rf -- "$work" || warn "Inspect $work"; fi
  if [[ -n ${lock:-} ]]; then rmdir "$lock" || warn "Inspect $lock"; fi
  if (( status )); then warn "Stopped during $stage. Inspect the message above before retrying."; fi
  exit "$status"
}

begin_install() {
  stage=preparation
  lock='' work='' rc_backup=''
  mkdir "$HOME/.init.lock" 2>/dev/null || die 'Cannot acquire ~/.init.lock. Check for another run or an interrupted install.'
  lock="$HOME/.init.lock"
  trap cleanup EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
  work=$(mktemp -d "$HOME/.init.XXXXXXXX")
}

step() {
  stage=$1
  step_index=$((step_index + 1))
  printf '\n  %s%u/%u%s  %s%s%s  ·  %ss\n' "$accent" "$step_index" "$step_count" \
    "$reset" "$bold" "$stage" "$reset" "$SECONDS"
}

safe_directory() {
  local path=$1
  [[ $path == "$HOME/"* && $path != *'/../'* && $path != *[[:cntrl:]]* ]] || die "Unsafe path: $path"
  while [[ $path != "$HOME" ]]; do
    if exists "$path"; then
      [[ -d $path && ! -L $path && -O $path ]] || die "Inspect directory or symlink: $path"
    fi
    path=${path%/*}
  done
}
