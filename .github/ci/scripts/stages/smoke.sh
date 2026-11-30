#!/usr/bin/env bash
# Clean-room check: install the packed tarball into an empty project and make
# sure everything compiles. Catches files missing from the tarball and code
# that only builds when the whole repo happens to be present.
set -euo pipefail
# shellcheck source=../lib/common.sh
source "${UPM_CI_HOME:-/opt/upm-ci}/lib/common.sh"

ensure_license
"$UPM_CI_HOME/make-project.sh" "$PROJECT_PKG" tarball

group "Compiling $(pkg_name)@$(pkg_version) from the tarball"

# Read back by the baked CompileCheck editor script.
export UPM_CI_PACKAGE_NAME="$(pkg_name)"

if ! unity_run nographics -projectPath "$PROJECT_PKG" -quit \
        -executeMethod UpmCi.CompileCheck.Run; then
    die "the packed package does not compile in a clean project"
fi
info "clean-room compilation OK"
endgroup
