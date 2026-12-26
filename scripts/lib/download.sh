# shellcheck shell=bash
# Pin both the release and the bytes. Update together using the digest field
# from the corresponding upstream GitHub release asset, never a mirror.
readonly MISE_RELEASE=v2026.12.19 FORGE_RELEASE=26.11.0-0
release_asset() {
  local suffix
  case "$1:$platform" in
    mise:linux-x64)   digest=7fee46c8757c9f54917b913f79658f9861b0f9fe02034c415277c94a6958fcf9 ;;
    mise:linux-arm64) digest=7f2ecbb43caa10644b2ecc0f8e8b31a51005632582f93a74d1cbcce374e4c954 ;;
    mise:macos-x64)   digest=177958f2fdb405c0172e7d89eea77be0645f3bf88ee7652815fe4d7e98127f39 ;;
    mise:macos-arm64) digest=ada2d1804276f4c4b7cd0cd289b54929f385ae2a2a55ac413ca79037da155bcd ;;
    forge:linux-x64)   suffix=Linux-x86_64;  digest=40056e9f80834988db372dd68fe3c62d1dde98ea1d83d47c68e3850e64d188d7 ;;
    forge:linux-arm64) suffix=Linux-aarch64; digest=52ee785a0d93d7ad9d917bb02acba83e4ffa86d5ea8d39e1fca34a0f88493648 ;;
    forge:macos-x64)   suffix=MacOSX-x86_64; digest=2852b36316bea41257e46078fb2c0562fa0fd05d9f0d3f5fb242abe449edea7e ;;
    forge:macos-arm64) suffix=MacOSX-arm64;  digest=f509ae502e54439ac040dc2bd16fe4fb6e94fcc69d268bc3ed4043e055bbcf73 ;;
    *) die 'No verified release for this platform' ;;
  esac
  if [[ $1 == mise ]]; then
    asset="mise-$MISE_RELEASE-$platform.tar.gz"
    url="https://github.com/jdx/mise/releases/download/$MISE_RELEASE/$asset"
  else
    asset="Miniforge3-$FORGE_RELEASE-$suffix.sh"
    url="https://github.com/conda-forge/miniforge/releases/download/$FORGE_RELEASE/$asset"
  fi
}

fetch_verified() {
  local asset digest url actual dest=$2
  release_asset "$1"
  note "Download  $asset"
  if available curl; then
    curl -q --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL \
      --connect-timeout 15 --max-time 900 --retry 3 -o "$dest" "$url"
  else
    wget --no-config --https-only --timeout=30 --tries=3 -O "$dest" "$url"
  fi
  if available sha256sum; then actual=$(sha256sum < "$dest")
  else actual=$(shasum -a 256 < "$dest"); fi
  [[ ${actual%% *} == "$digest" ]] || die "SHA-256 mismatch for $asset. Refusing to execute it."
  ok "SHA-256  $asset"
}
