#!/usr/bin/env bash
# Run only via ci/container.sh in a disposable image, never on the host.
set -euo pipefail
[[ ${INIT_CI_CONTAINER:-} == 1 && -e /.dockerenv && -x /kit/init.sh && $EUID == 0 ]] ||
  { echo 'Use bash ci/container.sh IMAGE' >&2; exit 2; }
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
cd /tmp
init=/kit/init.sh
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
reject() {
  local pattern=$1 output
  shift
  if output=$("$@" 2>&1); then fail "Expected rejection: $pattern"; fi
  printf '%s\n' "$output"
  [[ $output == *"$pattern"* ]] || fail "Missing diagnostic: $pattern"
}

if [[ -e /etc/alpine-release ]]; then
  reject 'glibc' "$init" --only mise --yes --allow-root
  [[ ! -e $HOME/.local/bin/mise && ! -e $HOME/.init.lock ]]
  exit 0
fi

reject '--allow-root' "$init" --only mise --yes
reject 'own account' env SUDO_USER=demo "$init" --only mise --yes --allow-root
[[ ! -e $HOME/.init.lock && ! -e $HOME/.local/bin/mise ]]
# Only provide transport, certificates and tools needed to exercise identities.
if command -v apt-get >/dev/null; then
  manager=apt-get
  export DEBIAN_FRONTEND=noninteractive
  apt-get -qq -o APT::Update::Error-Mode=any update
  apt-get -qq install -y --no-install-recommends ca-certificates curl sudo passwd util-linux
elif command -v dnf >/dev/null; then
  manager=dnf
  dnf -qy install ca-certificates sudo shadow-utils util-linux tar gzip
  if ! command -v curl >/dev/null; then dnf -qy install curl; fi
elif command -v pacman >/dev/null; then
  manager=pacman
  pacman -Syu --noconfirm --needed sudo curl ca-certificates tar gzip shadow util-linux
else
  fail "No known package manager on $TEST_IMAGE"
fi

useradd -m -s /bin/bash unpriv
useradd -m -s /bin/bash builder
user_run() {
  local user=$1
  shift
  runuser -u "$user" -- env -i "HOME=/home/$user" "USER=$user" "LOGNAME=$user" \
    SHELL=/bin/bash PATH="$PATH" LANG=C.UTF-8 "$@" </dev/null
}
if user_run unpriv sudo -n true 2>/dev/null; then fail 'Unexpected sudo access'; fi
for binary in git zsh mise; do
  if command -v "$binary" >/dev/null; then fail "Image already has $binary"; fi
done
# Verify a failed real transfer releases the lock before repeating the same install.
selection=jq
if [[ $TEST_IMAGE == debian:13-slim ]]; then selection=jq,git,zsh; fi
args=(--no-sudo --only "$selection")
user_run unpriv "$init" "${args[@]}" --dry-run
reject 'Stopped during User tools' user_run unpriv env HTTPS_PROXY=http://127.0.0.1:1 \
  "$init" "${args[@]}" --yes
[[ ! -e /home/unpriv/.local/bin/mise && ! -e /home/unpriv/.init.lock ]]
user_run unpriv "$init" "${args[@]}" --yes
user_run unpriv "$init" "${args[@]}" --doctor
user_run unpriv bash -ec '
  cd "$HOME"
  source /kit/dotfiles/activate
  test "$(jq -n 2+2)" = 4
  if [[ $1 == *,git,zsh ]]; then git --version; zsh --version; fi
' test "$selection"
repeat=$(user_run unpriv env MISE_OFFLINE=1 "$init" "${args[@]}" --yes)
printf '%s\n' "$repeat"
[[ $repeat != *'Installing first'* && $repeat != *'Download  '* ]]
[[ -z $(find /home/unpriv ! -user unpriv -print -quit) ]]
[[ ! -e /home/unpriv/.init.lock && ! -e /home/unpriv/.zshrc ]]
[[ ! -x /usr/bin/git && ! -x /usr/bin/zsh ]]

# Grant only the tested package manager, only to the second account.
printf 'builder ALL=(root) NOPASSWD: /usr/bin/%s\n' "$manager" >/etc/sudoers.d/init-ci
chmod 440 /etc/sudoers.d/init-ci
visudo -cf /etc/sudoers.d/init-ci
packages=packages
case "$TEST_IMAGE" in
  debian:13-slim|rockylinux/rockylinux:9|archlinux:base) packages=packages,native ;;
esac
reject 'Host prerequisites unavailable' user_run builder "$init" --only "$packages" --yes
user_run builder "$init" --sudo --only "$packages" --yes
user_run builder "$init" --only "$packages" --doctor
user_run builder git --version
user_run builder zsh --version
if [[ $packages == *,native ]]; then
  user_run builder bash -ec 'echo "int main(){return 0;}" | c++ -x c++ - -o "$HOME/check"; "$HOME/check"'
fi
[[ -z $(find /home/builder ! -user builder -print -quit) ]]
"$init" --only packages --allow-root --yes
if [[ $TEST_IMAGE == debian:13-slim && $(uname -m) == x86_64 ]]; then
  apt-get -qq install -y --no-install-recommends openssh-client openssh-server
  mkdir -p /run/sshd
  ssh-keygen -q -t ed25519 -N '' -f /tmp/client
  install -d -m 700 -o unpriv -g unpriv /home/unpriv/.ssh
  install -m 600 -o unpriv -g unpriv /tmp/client.pub /home/unpriv/.ssh/authorized_keys
  printf '[127.0.0.1]:2222 %s\n' "$(cat /etc/ssh/ssh_host_ed25519_key.pub)" >/tmp/known_hosts
  /usr/sbin/sshd -p 2222 -o ListenAddress=127.0.0.1 -o PermitRootLogin=no \
    -o AuthenticationMethods=publickey -o AllowUsers=unpriv
  ssh -F /dev/null -nT -o BatchMode=yes -o StrictHostKeyChecking=yes \
    -o UserKnownHostsFile=/tmp/known_hosts -i /tmp/client -p 2222 unpriv@127.0.0.1 \
    'set -e; test ! -t 0; /kit/init.sh --only jq --yes; /kit/init.sh --only jq --doctor'
fi
