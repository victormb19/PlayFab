#!/usr/bin/env bash
# Runs the package test suites in an empty project that references the repo as
# a local path package, so NUnit results, coverage and the generated .csproj
# all point at the real sources (Sonar maps files by path).
set -euo pipefail
# shellcheck source=../lib/common.sh
source "${UPM_CI_HOME:-/opt/upm-ci}/lib/common.sh"

ensure_license
"$UPM_CI_HOME/make-project.sh" "$PROJECT_SRC" local

mkdir -p "$ARTIFACTS_DIR" "$ARTIFACTS_DIR/coverage"
filters="$(cfg '.coverageAssemblyFilters' '+*')"
coverage_options="generateAdditionalMetrics;generateHtmlReport;assemblyFilters:$filters"
failed=0

for mode in $(cfg_json '.testModes' '["editmode","playmode"]' | jq -r '.[]'); do
    case "$mode" in
        editmode) platform=EditMode; graphics=nographics ;;
        playmode) platform=PlayMode; graphics=graphics ;;
        *) die "unknown test mode '$mode' in $CONFIG_FILE" ;;
    esac

    # A coverage run clears its results folder first, so each mode gets its
    # own or PlayMode would wipe the EditMode coverage.
    mkdir -p "$ARTIFACTS_DIR/coverage/$mode"

    group "Unity tests: $platform"
    # -generateSolution makes the baked SolutionSync emit the .sln that the
    # sonar stage builds, without paying for a second Unity session.
    if unity_run "$graphics" \
            -projectPath "$PROJECT_SRC" \
            -runTests \
            -testPlatform "$platform" \
            -testResults "$ARTIFACTS_DIR/${mode}-results.xml" \
            -enableCodeCoverage \
            -coverageResultsPath "$ARTIFACTS_DIR/coverage/$mode" \
            -coverageOptions "$coverage_options" \
            -debugCodeOptimization \
            -generateSolution; then
        info "$platform tests passed"
    else
        code=$?
        err "$platform tests failed (unity exit code $code)"
        failed=1
    fi
    endgroup
done

[ "$failed" -eq 0 ] || die "test stage failed; see the uploaded NUnit results"
