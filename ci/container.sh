#!/usr/bin/env bash
# Only the verified kit and the test driver are mounted into the container.
set -euo pipefail
cd "$(dirname "$0")/.."
image=${1:?provide the exact image:tag from ci/images.lock}
digest=$(awk -v name="$image" '$1 == name {print $2}' ci/images.lock)
[[ $digest =~ ^sha256:[a-f0-9]{64}$ ]] || { echo "No unique digest for $image" >&2; exit 1; }
python3 -B ci/kit.py
kit=$(mktemp -d)
trap 'rm -rf -- "$kit"' EXIT
tar -xzf dist/init-kit.tar.gz -C "$kit"
chmod 755 "$kit"
cp ci/distro.sh "$kit/ci-distro.sh"
cp ci/probe.sh "$kit/"
docker run --rm --init --mount "type=bind,source=$kit,target=/kit,readonly" \
  --env INIT_CI_CONTAINER=1 --env "TEST_IMAGE=$image" \
  --entrypoint /bin/sh "$image@$digest" -ec '
    if [ -f /etc/alpine-release ]; then apk add --no-cache bash; fi
    exec /bin/bash /kit/ci-distro.sh
  '
