#!/usr/bin/env bash
# Materialises an empty Unity project from the baked template and installs the
# package under test into it.
#
#   make-project.sh <dest-dir> <tarball|local>
#
#     tarball  the packed .tgz is installed, exactly as a consumer would get it
#              from the registry (Unity extracts it into Library/PackageCache)
#     local    the repo working tree is installed as a local path package, so
#              .csproj / coverage paths point at the real sources (Sonar needs it)
set -euo pipefail
# shellcheck source=lib/common.sh
source "${UPM_CI_HOME:-/opt/upm-ci}/lib/common.sh"

dest="$1"
mode="$2"
name="$(pkg_name)"

[ -d "$TEMPLATE_DIR" ] || die "project template not found at $TEMPLATE_DIR"

group "Preparing $mode project at $dest"

# Only the generated bits are thrown away; Library is a symlink into the host
# cache and must survive, so the project dir itself is cleaned selectively.
rm -rf "$dest/Assets" "$dest/ProjectSettings" "$dest/Packages"
mkdir -p "$dest"
cp -r "$TEMPLATE_DIR/." "$dest/"
mkdir -p "$dest/Assets/Editor" "$dest/Assets/Plugins" "$dest/Packages"

# Warm Library across runs: <cache>/library/<package>/<project-name> lives on
# the host. Keyed by package so the repos sharing this machine never reimport
# each other's projects.
if [ -d "$CACHE_DIR" ] && [ -w "$CACHE_DIR" ]; then
    library_cache="$CACHE_DIR/library/$name/$(basename "$dest")"
    mkdir -p "$library_cache"
    if [ ! -L "$dest/Library" ]; then
        rm -rf "$dest/Library"
        ln -s "$library_cache" "$dest/Library"
    fi
    info "Library cache: $library_cache"
else
    warn "cache dir $CACHE_DIR missing or read-only; every run will reimport from scratch"
fi

# UPM resolves local paths relative to the Packages folder.
case "$mode" in
    tarball)
        [ -f "$TARBALL" ] || die "tarball not found at $TARBALL (run the pack stage first)"
        package_ref="file:$(realpath --relative-to="$dest/Packages" "$TARBALL")"
        # The cached Library would happily reuse a previous extraction of the
        # same name@version, hiding changes that did not bump the version.
        rm -rf "$dest"/Library/PackageCache/"$name"*
        ;;
    local)
        package_ref="file:$(realpath --relative-to="$dest/Packages" "$PACKAGE_DIR")"
        ;;
    *)
        die "unknown project mode '$mode' (expected 'tarball' or 'local')"
        ;;
esac
info "$name -> $package_ref"

# scopedRegistries lets a package depend on siblings published to the local
# registry (com.ajeitese.*). Left out of the manifest when the config has none.
jq -n \
    --argjson deps "$(cfg_json '.dependencies' '{}')" \
    --argjson testables "$(cfg_json '.testables' "[\"$name\"]")" \
    --argjson registries "$(cfg_json '.scopedRegistries' '[]')" \
    --arg name "$name" \
    --arg ref "$package_ref" \
    '{dependencies: ($deps + {($name): $ref}), testables: $testables}
     + (if ($registries | length) > 0 then {scopedRegistries: $registries} else {} end)' \
    > "$dest/Packages/manifest.json"
cat "$dest/Packages/manifest.json"

# Editor helpers baked into the image: both are inert unless explicitly asked
# for (-generateSolution / -executeMethod), so they ship to every project.
cp "$UPM_CI_ASSETS/"*.cs "$UPM_CI_ASSETS/"*.cs.meta "$dest/Assets/Editor/"

# Test-only managed plugins the package brings itself (NSubstitute & friends).
plugins_dir="$PACKAGE_DIR/$(cfg '.plugins' '.github/ci/plugins')"
if [ -d "$plugins_dir" ] && compgen -G "$plugins_dir/*.dll" >/dev/null; then
    cp "$plugins_dir"/*.dll "$plugins_dir"/*.dll.meta "$dest/Assets/Plugins/" 2>/dev/null || \
        cp "$plugins_dir"/*.dll "$dest/Assets/Plugins/"
    info "test plugins: $(cd "$plugins_dir" && echo *.dll)"
fi

endgroup
