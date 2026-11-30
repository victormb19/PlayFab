#!/usr/bin/env bash
# UPM package validation, run against the extracted tarball rather than the
# repo: what ships is what gets checked. Errors block the publish, warnings
# only annotate the run.
set -euo pipefail
# shellcheck source=../lib/common.sh
source "${UPM_CI_HOME:-/opt/upm-ci}/lib/common.sh"

name="$(pkg_name)"
version="$(pkg_version)"
group "Validating $name@$version"

[ -f "$TARBALL" ] || die "tarball not found at $TARBALL (run the pack stage first)"

extract="$WORK_DIR/validate"
rm -rf "$extract"
mkdir -p "$extract" "$ARTIFACTS_DIR"
tar -xzf "$TARBALL" -C "$extract"
root="$extract/package"
[ -d "$root" ] || die "tarball has no package/ root folder"

report="$ARTIFACTS_DIR/validation-report.txt"
: > "$report"
errors=0
warnings=0

fail()    { err  "$*"; echo "ERROR    $*" >> "$report"; errors=$((errors + 1)); }
soft()    { warn "$*"; echo "WARNING  $*" >> "$report"; warnings=$((warnings + 1)); }
passed()  { echo "ok       $*" >> "$report"; }

# --------------------------------------------------------- package.json ---

manifest="$root/package.json"
[ -f "$manifest" ] || die "package.json missing from the tarball"

for field in name version displayName description unity; do
    if [ -z "$(jq -r ".$field // empty" "$manifest")" ]; then
        fail "package.json: '$field' is required and missing/empty"
    fi
done

if ! printf '%s' "$name" | grep -Eq '^[a-z0-9]+([._-][a-z0-9]+)*$'; then
    fail "package.json: name '$name' must be lowercase (letters, digits, . _ -)"
elif [ "$(printf '%s' "$name" | tr -cd '.' | wc -c)" -lt 2 ]; then
    fail "package.json: name '$name' should follow the com.company.package convention"
else
    passed "name '$name'"
fi

if printf '%s' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)*$'; then
    passed "version '$version' is valid semver"
else
    fail "package.json: version '$version' is not valid semver"
fi

for field in documentationUrl licensesUrl; do
    [ -n "$(jq -r ".$field // empty" "$manifest")" ] || soft "package.json: '$field' is empty"
done
[ -n "$(jq -r '.author.email // empty' "$manifest")" ] || soft "package.json: author.email is empty"

for doc in README.md CHANGELOG.md LICENSE.md; do
    if [ -f "$root/$doc" ]; then passed "$doc present"; else soft "$doc is missing from the package"; fi
done

# ------------------------------------------------------- shipped content ---

cd "$root"

for unwanted in .github .claude Library Temp obj node_modules; do
    [ -e "$unwanted" ] && fail "development-only path shipped in the tarball: $unwanted"
done
if compgen -G "*.csproj" >/dev/null || compgen -G "*.sln" >/dev/null || compgen -G "*.slnx" >/dev/null; then
    fail "generated .csproj/.sln shipped in the tarball"
fi

while IFS= read -r -d '' path; do
    rel="${path#./}"
    case "$rel" in
        .*|*/.*) continue ;;   # Unity ignores dot-prefixed entries, so do we
        *.meta)  continue ;;
    esac
    [ -e "$rel.meta" ] || fail "missing .meta for $rel"
done < <(find . -mindepth 1 -print0)

while IFS= read -r -d '' path; do
    rel="${path#./}"
    [ -e "${rel%.meta}" ] || fail "orphan .meta without its asset: $rel"
done < <(find . -mindepth 1 -name '*.meta' -print0)

asmdef_names="$WORK_DIR/asmdef-names.txt"
: > "$asmdef_names"
while IFS= read -r -d '' asmdef; do
    file_name="$(basename "$asmdef" .asmdef)"
    declared="$(jq -r '.name // empty' "$asmdef")"
    if [ -z "$declared" ]; then
        fail "asmdef without a name: ${asmdef#./}"
    elif [ "$declared" != "$file_name" ]; then
        fail "asmdef name '$declared' does not match its file name '$file_name' (${asmdef#./})"
    fi
    echo "$declared" >> "$asmdef_names"
done < <(find . -name '*.asmdef' -print0)

while IFS= read -r duplicate; do
    [ -n "$duplicate" ] && fail "duplicate assembly name in the package: $duplicate"
done < <(sort "$asmdef_names" | uniq -d)

# ------------------------------------------------------------- registry ---

if [ -n "${UPM_REGISTRY:-}" ]; then
    published="$(npm view "$name" version --registry "$UPM_REGISTRY" 2>/dev/null || true)"
    if [ -z "$published" ]; then
        passed "no previous release in $UPM_REGISTRY; this would be the first"
    elif [ "$published" = "$version" ]; then
        soft "version $version is already published; the publish stage will be skipped"
    elif [ "$(printf '%s\n%s\n' "$published" "$version" | sort -V | tail -n1)" != "$version" ]; then
        fail "version $version is older than the published $published"
    else
        passed "version $version supersedes the published $published"
    fi
fi

# ----------------------------------------------------------------------- ---

info "validation: $errors error(s), $warnings warning(s) -- full report at $report"
cat "$report"
endgroup

[ "$errors" -eq 0 ] || die "package validation failed"
