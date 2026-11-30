#!/usr/bin/env bash
# Publishes every tagged version of every UPM package repo to the registry.
# Idempotent: versions already in the registry are skipped.
#
#   UPM_REGISTRY=http://localhost:4873 UPM_TOKEN=xxx publish-all.sh [packages-root]
#
# packages-root (default: the parent of this repo) is scanned one level deep
# for directories holding a package.json. For each one:
#   - every git tag v<semver> is exported with git archive and published with
#     the version its own package.json carries;
#   - a repo with no v* tags publishes its working tree as it is.
# Needs git, npm and jq on the host; no Docker and no Unity involved.
set -euo pipefail

registry="${UPM_REGISTRY:-http://localhost:4873}"
registry="${registry%/}"
[ -n "${UPM_TOKEN:-}" ] || { echo "UPM_TOKEN is not set" >&2; exit 1; }
for cmd in git npm jq; do
    command -v "$cmd" >/dev/null 2>&1 || { echo "required command not found: $cmd" >&2; exit 1; }
done

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="${1:-$(cd "$script_dir/../../.." && pwd)}"
root="$(cd "$root" && pwd)"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Credentials scoped to the registry host, in a throwaway npmrc.
export NPM_CONFIG_USERCONFIG="$work/npmrc"
{
    echo "registry=$registry"
    echo "//${registry#*://}/:_authToken=$UPM_TOKEN"
} > "$NPM_CONFIG_USERCONFIG"
chmod 600 "$NPM_CONFIG_USERCONFIG"

published=0 skipped=0 failed=0

# publish_dir <dir> <label>
publish_dir() {
    local dir="$1" label="$2" name version existing tarball
    name="$(jq -r '.name // empty' "$dir/package.json")"
    version="$(jq -r '.version // empty' "$dir/package.json")"
    if [ -z "$name" ] || [ -z "$version" ]; then
        printf '  [x] %s: package.json without name/version\n' "$label"
        failed=$((failed + 1)); return 0
    fi
    existing="$(npm view "$name@$version" version --registry "$registry" 2>/dev/null || true)"
    if [ -n "$existing" ]; then
        printf '  [=] %s  %s@%s already in the registry\n' "$label" "$name" "$version"
        skipped=$((skipped + 1)); return 0
    fi
    tarball="$(cd "$dir" && npm pack --json --pack-destination "$work" 2>/dev/null | jq -r '.[0].filename')"
    if [ -z "$tarball" ] || [ ! -f "$work/$tarball" ]; then
        printf '  [x] %s: npm pack failed\n' "$label"
        failed=$((failed + 1)); return 0
    fi
    if npm publish "$work/$tarball" --registry "$registry" >/dev/null 2>&1; then
        printf '  [+] %s  %s@%s published\n' "$label" "$name" "$version"
        published=$((published + 1))
    else
        printf '  [x] %s  %s@%s publish failed\n' "$label" "$name" "$version"
        failed=$((failed + 1))
    fi
    rm -f "$work/$tarball"
}

for repo in "$root"/*/; do
    repo="${repo%/}"
    [ -f "$repo/package.json" ] || continue
    printf '\n%s\n' "$(basename "$repo")"

    if ! git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        publish_dir "$repo" "working tree"
        continue
    fi

    mapfile -t tags < <(git -C "$repo" tag -l 'v[0-9]*' | sort -V)
    if [ "${#tags[@]}" -eq 0 ]; then
        publish_dir "$repo" "working tree (no tags)"
        continue
    fi

    for tag in "${tags[@]}"; do
        export_dir="$work/$(basename "$repo")-$tag"
        mkdir -p "$export_dir"
        git -C "$repo" archive "$tag" | tar -x -C "$export_dir"
        if [ -f "$export_dir/package.json" ]; then
            publish_dir "$export_dir" "$tag"
        else
            printf '  [x] %s: no package.json at that tag\n' "$tag"
            failed=$((failed + 1))
        fi
        rm -rf "$export_dir"
    done
done

printf '\npublished %d, already there %d, failed %d\n' "$published" "$skipped" "$failed"
[ "$failed" -eq 0 ]
