#!/usr/bin/env bash
# Publishes the packed tarball to the local registry, but only when its version
# is not there yet -- pushing an unchanged version to main must not fail the run.
set -euo pipefail
# shellcheck source=../lib/common.sh
source "${UPM_CI_HOME:-/opt/upm-ci}/lib/common.sh"

name="$(pkg_name)"
version="$(pkg_version)"
registry="${UPM_REGISTRY:-}"
registry="${registry%/}"
[ -n "$registry" ] || die "UPM_REGISTRY is not set"
[ -f "$TARBALL" ] || die "tarball not found at $TARBALL (run the pack stage first)"

group "Publishing $name@$version to $registry"

mkdir -p "$ARTIFACTS_DIR"
result="$ARTIFACTS_DIR/publish-result.json"

if [ -n "${UPM_TOKEN:-}" ]; then
    # Scope the credential to the registry host so nothing leaks elsewhere.
    npmrc="${HOME:-/root}/.npmrc"
    {
        echo "registry=$registry"
        echo "//${registry#*://}/:_authToken=$UPM_TOKEN"
    } > "$npmrc"
    chmod 600 "$npmrc"
else
    warn "UPM_TOKEN is not set; publishing anonymously (only works on an open registry)"
fi

published="$(npm view "$name@$version" version --registry "$registry" 2>/dev/null || true)"
if [ -n "$published" ]; then
    info "$name@$version is already in the registry -- nothing to publish"
    jq -n --arg n "$name" --arg v "$version" \
        '{name: $n, version: $v, published: false, reason: "already-published"}' > "$result"
    endgroup
    exit 0
fi

publish_args=("$TARBALL" --registry "$registry")
if [ "${UPM_DRY_RUN:-0}" = "1" ]; then
    info "UPM_DRY_RUN=1 -- running npm publish --dry-run"
    publish_args+=(--dry-run)
fi

npm publish "${publish_args[@]}"

if [ "${UPM_DRY_RUN:-0}" = "1" ]; then
    jq -n --arg n "$name" --arg v "$version" \
        '{name: $n, version: $v, published: false, reason: "dry-run"}' > "$result"
else
    info "published $name@$version"
    jq -n --arg n "$name" --arg v "$version" \
        '{name: $n, version: $v, published: true, reason: "new-version"}' > "$result"
fi
endgroup
