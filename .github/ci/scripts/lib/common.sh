#!/usr/bin/env bash
# Shared helpers for the UPM CI pipeline.
#
# Package-agnostic on purpose: everything specific to a package comes either
# from its package.json or from its .github/ci/upm-ci.json, so the same baked
# image drives every Unity package repo.

UPM_CI_HOME="${UPM_CI_HOME:-/opt/upm-ci}"
PACKAGE_DIR="${PACKAGE_DIR:-/workspace}"
WORK_DIR="${WORK_DIR:-/work}"
ARTIFACTS_DIR="${ARTIFACTS_DIR:-$PACKAGE_DIR/artifacts}"
CACHE_DIR="${CACHE_DIR:-/cache}"
CONFIG_FILE="${UPM_CI_CONFIG:-$PACKAGE_DIR/.github/ci/upm-ci.json}"
# Assets and the project template always come from the image, so UPM_CI_HOME can
# be pointed at a mounted checkout to iterate on the scripts without rebuilding.
UPM_CI_ASSETS="${UPM_CI_ASSETS:-/opt/upm-ci/assets}"
TEMPLATE_DIR="${UPM_CI_TEMPLATE:-/opt/upm-ci/unity-project-template}"

PKG_JSON="$PACKAGE_DIR/package.json"
TARBALL="$WORK_DIR/pkg.tgz"
PROJECT_SRC="$WORK_DIR/project-src"
PROJECT_PKG="$WORK_DIR/project-pkg"

# ---------------------------------------------------------------- logging ---

_in_actions() { [ "${GITHUB_ACTIONS:-}" = "true" ]; }

group()    { if _in_actions; then echo "::group::$*"; else printf '\n==> %s\n' "$*"; fi; }
endgroup() { if _in_actions; then echo "::endgroup::"; fi; }
info()     { echo "[upm-ci] $*"; }
warn()     { if _in_actions; then echo "::warning::$*"; else echo "[upm-ci][warn] $*" >&2; fi; }
err()      { if _in_actions; then echo "::error::$*";   else echo "[upm-ci][error] $*" >&2; fi; }
die()      { err "$*"; exit 1; }

# ------------------------------------------------------- package / config ---

# pkg <jq-expr> -> value from the package's package.json ("" when absent)
pkg() {
    [ -f "$PKG_JSON" ] || die "package.json not found at $PKG_JSON"
    jq -r "$1 // empty" "$PKG_JSON"
}

# cfg <jq-expr> [default] -> scalar from upm-ci.json, falling back to default
cfg() {
    local expr="$1" def="${2-}" value=""
    if [ -f "$CONFIG_FILE" ]; then
        value="$(jq -r "$expr // empty" "$CONFIG_FILE" 2>/dev/null || true)"
    fi
    printf '%s' "${value:-$def}"
}

# cfg_json <jq-expr> [default-json] -> raw JSON fragment from upm-ci.json
cfg_json() {
    local expr="$1" def="${2:-null}" value=""
    if [ -f "$CONFIG_FILE" ]; then
        value="$(jq -c "$expr // empty" "$CONFIG_FILE" 2>/dev/null || true)"
    fi
    printf '%s' "${value:-$def}"
}

pkg_name()    { pkg '.name'; }
pkg_version() { pkg '.version'; }

# ----------------------------------------------------------------- unity ----

unity_bin() {
    local candidate
    for candidate in "${UNITY_PATH:-/opt/unity}/Editor/Unity" /opt/unity/Editor/Unity; do
        [ -x "$candidate" ] && { printf '%s' "$candidate"; return 0; }
    done
    die "Unity editor binary not found (looked under \${UNITY_PATH:-/opt/unity}/Editor)."
}

# Unity 6 Personal: an entitlement license activated inside this image (see
# setup-machine.sh license), bind-mounted by the runner. The legacy .ulf and
# the UNITY_LICENSE fallback stay for Pro/Enterprise seats and hosted runners.
ensure_license() {
    local entitlement="${HOME:-/root}/.config/unity3d/Unity/licenses/UnityEntitlementLicense.xml"
    local dest="${HOME:-/root}/.local/share/unity3d/Unity/Unity_lic.ulf"
    if [ -f "$entitlement" ]; then
        info "Unity license found at $entitlement"
        return 0
    fi
    if [ -f "$dest" ]; then
        info "Unity license found at $dest"
        return 0
    fi
    if [ -n "${UNITY_LICENSE:-}" ]; then
        mkdir -p "$(dirname "$dest")"
        printf '%s' "$UNITY_LICENSE" > "$dest"
        info "Unity license written from \$UNITY_LICENSE"
        return 0
    fi
    die "No Unity license: mount the licenses folder at $(dirname "$entitlement"), a .ulf at $dest, or set \$UNITY_LICENSE."
}

# unity_run <graphics|nographics> <unity args...>
# Always under xvfb: PlayMode needs a display even in batchmode.
unity_run() {
    local mode="$1"; shift
    local args=(-batchmode -nographics)
    [ "$mode" = "graphics" ] && args=(-batchmode)

    # Resolved up front so a missing editor fails here, not inside xvfb.
    local editor
    editor="$(unity_bin)"

    info "unity $*"
    # UPM_REGISTRY is for npm (validate/publish). Unity's Package Manager reads
    # the same variable as its default registry and would then resolve every
    # com.unity.* package against our Verdaccio instead of packages.unity.com.
    set +e
    env -u UPM_REGISTRY -u UPM_TOKEN \
        xvfb-run --auto-servernum --server-args='-screen 0 640x480x24' \
        "$editor" "${args[@]}" -logFile - "$@"
    local code=$?
    set -e
    return $code
}

require_cmd() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found in image: $1"
}
