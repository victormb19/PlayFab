#!/usr/bin/env bash
# Sonar analysis. Builds the .sln that the test stage made Unity generate, so
# the C# projects resolve their UnityEngine/UnityEditor HintPaths against the
# editor installed in this very image.
#
# The analysis scope comes from the repo's quality.json, the same file that
# apply-quality.sh uses for the profile and the gate, so all the criteria live
# in one versioned place.
set -euo pipefail
# shellcheck source=../lib/common.sh
source "${UPM_CI_HOME:-/opt/upm-ci}/lib/common.sh"

[ -n "${SONAR_TOKEN:-}" ] || die "SONAR_TOKEN is not set"

project_key="$(cfg '.sonar.projectKey')"
project_name="$(cfg '.sonar.projectName')"
host_url="$(cfg '.sonar.hostUrl' 'http://host.docker.internal:9000')"
organization="$(cfg '.sonar.organization')"
quality_file="$PACKAGE_DIR/$(cfg '.sonar.qualityFile' '.github/ci/sonar/quality.json')"
wait_for_gate="$(cfg '.sonar.waitForQualityGate' 'true')"

[ -n "$project_key" ] || die "sonar.projectKey missing from $CONFIG_FILE"

# com.unity.ide.visualstudio 2.0.26+ emits the XML .slnx format instead of
# .sln; dotnet 9.0.200+ builds either one.
solution="$(find "$PROJECT_SRC" -maxdepth 1 \( -name '*.sln' -o -name '*.slnx' \) | head -n1)"
[ -n "$solution" ] \
    || die "no .sln/.slnx in $PROJECT_SRC -- the test stage must run first (it passes -generateSolution)"

group "Sonar analysis of $project_key at $host_url"

# The repo is bind-mounted and owned by the host user; git blame needs this.
git config --global --add safe.directory "$PACKAGE_DIR"

begin_args=(
    /k:"$project_key"
    /d:sonar.host.url="$host_url"
    /d:sonar.token="$SONAR_TOKEN"
    /d:sonar.projectBaseDir="$PACKAGE_DIR"
    /d:sonar.cs.opencover.reportsPaths="$ARTIFACTS_DIR/coverage/**/TestCoverageResults_*.xml"
    /d:sonar.cs.nunit.reportsPaths="$ARTIFACTS_DIR/*-results.xml"
)
[ -n "$project_name" ] && begin_args+=(/n:"$project_name")

# /o: is a SonarCloud concept; a self-hosted server rejects it.
case "$host_url" in
    *sonarcloud.io*)
        [ -n "$organization" ] || die "sonar.organization is required for SonarCloud"
        begin_args+=(/o:"$organization")
        ;;
esac

if [ -f "$quality_file" ]; then
    while IFS= read -r property; do
        [ -n "$property" ] && begin_args+=(/d:"$property")
    done < <(jq -r '(.scope // {}) | to_entries[] | "\(.key)=\(.value)"' "$quality_file")
    info "scope from $(basename "$quality_file")"
else
    warn "no $quality_file; analysing everything but the .meta files"
    begin_args+=(/d:sonar.exclusions="**/*.meta,.github/**")
fi

# Makes `end` block on the server's verdict and fail the run when the quality
# gate is red -- that is what turns quality.json into a build criterion.
if [ "$wait_for_gate" = "true" ]; then
    begin_args+=(/d:sonar.qualitygate.wait=true)
    info "the build fails if the quality gate is red"
fi

cd "$WORK_DIR"
dotnet sonarscanner begin "${begin_args[@]}"
dotnet build "$solution"
dotnet sonarscanner end /d:sonar.token="$SONAR_TOKEN"
endgroup
