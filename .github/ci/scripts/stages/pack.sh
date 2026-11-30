#!/usr/bin/env bash
# Packs the repo into the tarball that every later stage consumes: the same
# artifact is compile-tested and, if the version is new, published.
set -euo pipefail
# shellcheck source=../lib/common.sh
source "${UPM_CI_HOME:-/opt/upm-ci}/lib/common.sh"

group "Packing $(pkg_name)@$(pkg_version)"

mkdir -p "$WORK_DIR" "$ARTIFACTS_DIR"
rm -f "$TARBALL"

cd "$PACKAGE_DIR"
filename="$(npm pack --json --pack-destination "$WORK_DIR" | jq -r '.[0].filename')"
[ -n "$filename" ] && [ -f "$WORK_DIR/$filename" ] || die "npm pack produced no tarball"
mv "$WORK_DIR/$filename" "$TARBALL"

cp "$TARBALL" "$ARTIFACTS_DIR/$filename"
info "tarball: $filename ($(du -h "$TARBALL" | cut -f1))"
tar -tzf "$TARBALL" | sort

endgroup
