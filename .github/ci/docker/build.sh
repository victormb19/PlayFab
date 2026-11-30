#!/usr/bin/env bash
# Builds the shared CI image into the local Docker daemon of the CI machine.
#
#   .github/ci/docker/build.sh              # version from upm-ci.json
#   UNITY_VERSION=6000.4.6f1 .../build.sh   # any other editor
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ci_dir="$(dirname "$here")"

if [ -z "${UNITY_VERSION:-}" ]; then
    UNITY_VERSION="$(sed -n 's/.*"unityVersion"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
        "$ci_dir/upm-ci.json" | head -n1)"
fi
[ -n "$UNITY_VERSION" ] || { echo "cannot determine UNITY_VERSION" >&2; exit 1; }

IMAGE="${IMAGE:-unity-upm-ci}"
UNITY_IMAGE_TAG="${UNITY_IMAGE_TAG:-ubuntu-${UNITY_VERSION}-base-3}"

# Stamped by the workflow with a hash of .github/ci, so it can tell whether the
# image already in the daemon is still up to date.
label_args=()
if [ -n "${IMAGE_LABEL:-}" ]; then
    label_args=(--label "upm-ci.sources=$IMAGE_LABEL")
fi

echo "Building $IMAGE:$UNITY_VERSION from unityci/editor:$UNITY_IMAGE_TAG"
docker build \
    --build-arg "UNITY_VERSION=$UNITY_VERSION" \
    --build-arg "UNITY_IMAGE_TAG=$UNITY_IMAGE_TAG" \
    "${label_args[@]}" \
    -t "$IMAGE:$UNITY_VERSION" \
    -t "$IMAGE:latest" \
    -f "$here/Dockerfile" \
    "$ci_dir"
