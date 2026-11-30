#!/usr/bin/env bash
# Entry point of the shared Unity UPM CI image.
#
#   pipeline.sh [stage ...]      default: pack smoke test validate
#
# Stages (each one is an independent script under stages/):
#   pack      npm pack the repo into the tarball everything else consumes
#   smoke     install that tarball in an empty project and compile it
#   test      run EditMode/PlayMode tests with coverage against the sources
#   sonar     build the generated .sln and push the analysis to SonarCloud
#   validate  check the tarball against the UPM packaging rules
#   publish   npm publish the tarball if that version is not in the registry
#
# Everything the pipeline needs is baked into the image; a package repo only
# supplies its sources, .github/ci/upm-ci.json and (optionally) test plugins.
set -euo pipefail
# shellcheck source=lib/common.sh
source "${UPM_CI_HOME:-/opt/upm-ci}/lib/common.sh"

STAGES=("$@")
[ "${#STAGES[@]}" -eq 0 ] && STAGES=(pack smoke test validate)

for stage in "${STAGES[@]}"; do
    [ -f "$UPM_CI_HOME/stages/$stage.sh" ] || die "unknown stage '$stage'"
done

# Files created inside the container are root-owned; hand the workspace back so
# the runner can clean it up on the next checkout.
restore_ownership() {
    local code=$?
    if [ -n "${HOST_UID:-}" ]; then
        chown -R "$HOST_UID:${HOST_GID:-$HOST_UID}" "$PACKAGE_DIR" 2>/dev/null || true
    fi
    return $code
}
trap restore_ownership EXIT

require_cmd jq
require_cmd npm

[ -f "$PKG_JSON" ] || die "no package.json at $PACKAGE_DIR -- is the repo mounted?"
[ -f "$CONFIG_FILE" ] || warn "no CI config at $CONFIG_FILE; falling back to defaults"

git config --global --add safe.directory "$PACKAGE_DIR" 2>/dev/null || true

# Share the UPM package cache across runs and across package repos.
if [ -d "$CACHE_DIR" ] && [ -w "$CACHE_DIR" ]; then
    mkdir -p "$CACHE_DIR/upm" "${HOME:-/root}/.config/unity3d"
    ln -sfn "$CACHE_DIR/upm" "${HOME:-/root}/.config/unity3d/cache"
fi

mkdir -p "$WORK_DIR" "$ARTIFACTS_DIR"

info "package : $(pkg_name)@$(pkg_version)"
info "unity   : ${UNITY_VERSION:-unknown}"
info "stages  : ${STAGES[*]}"

for stage in "${STAGES[@]}"; do
    "$UPM_CI_HOME/stages/$stage.sh"
done

info "pipeline finished: ${STAGES[*]}"
