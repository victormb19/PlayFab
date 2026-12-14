#!/usr/bin/env bash
# One-shot provisioning of the Linux CI machine for the shared Unity UPM
# pipeline. Idempotent: re-run it after any change to .github/ci.
#
#   .github/ci/setup-machine.sh                 everything (default)
#   .github/ci/setup-machine.sh check image     just those steps
#
# Steps
#   check         docker, disk space, tooling, runner registration
#   dirs          create /srv/unity-ci/{license,cache}
#   image         build unity-upm-ci:<unityVersion> into the local daemon
#   license       verify the entitlement license, or activate one (asks for the Unity ID)
#   registry      start the self-hosted Verdaccio and check it from host and container
#   registry-user create the publisher account and print its token (UPM_TOKEN)
#   sonarqube     start the self-hosted SonarQube (PostgreSQL + server)
#   sonar-config  push quality.json to it (gate, profile, custom rules)
#   verify        run pack + smoke + test + validate end to end
#   publish-dry   run the publish stage with --dry-run
#   publish-all   publish every tagged version of every package repo (see scripts/publish-all.sh)
#   runners       register one Actions runner per package repo (see RUNNER_REPOS)
#   summary       what is left to configure on the GitHub side
#
# Overridable: UNITY_CI_ROOT, IMAGE, UPM_REGISTRY, UPM_TOKEN, UPM_USER, UPM_PASSWORD,
#              SONAR_ADMIN_TOKEN, RUNNER_REPOS, RUNNERS_ROOT, RUNNER_VERSION
set -euo pipefail

UNITY_CI_ROOT="${UNITY_CI_ROOT:-/srv/unity-ci}"
IMAGE="${IMAGE:-unity-upm-ci}"
UPM_REGISTRY="${UPM_REGISTRY:-http://host.docker.internal:4873}"

# Unity 6 Personal licenses are entitlement files bound to the machine that
# activated them, so every container runs under the same fixed hostname and
# mounts the same licenses folder (read-write: the client refreshes it).
LICENSE_DIR="$UNITY_CI_ROOT/license/licenses"
LICENSE_FILE="$LICENSE_DIR/UnityEntitlementLicense.xml"
CACHE_DIR="$UNITY_CI_ROOT/cache"
CONTAINER_LICENSE_DIR=/root/.config/unity3d/Unity/licenses
CONTAINER_HOSTNAME=unity-ci
SONAR_COMPOSE=.github/ci/sonar/docker-compose.yml
REGISTRY_COMPOSE=.github/ci/registry/docker-compose.yml

# ------------------------------------------------------------------ output ---

if [ -t 1 ]; then
    BOLD=$'\033[1m'; RED=$'\033[31m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; OFF=$'\033[0m'
else
    BOLD=''; RED=''; GREEN=''; YELLOW=''; OFF=''
fi

step() { printf '\n%s==> %s%s\n' "$BOLD" "$*" "$OFF"; }
ok()   { printf '  %s[ok]%s %s\n' "$GREEN" "$OFF" "$*"; }
note() { printf '       %s\n' "$*"; }
warn() { printf '  %s[!]%s %s\n' "$YELLOW" "$OFF" "$*"; }
fail() { printf '  %s[x]%s %s\n' "$RED" "$OFF" "$*" >&2; exit 1; }

as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        fail "need root for: $* (install sudo or run this script as root)"
    fi
}

# ------------------------------------------------------------------- setup ---

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"
cd "$repo_root"

[ -f .github/ci/upm-ci.json ] \
    || fail "run this from a clone of the package repo (no .github/ci/upm-ci.json here)"

UNITY_VERSION="$(sed -n 's/.*"unityVersion"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
    .github/ci/upm-ci.json | head -n1)"
[ -n "$UNITY_VERSION" ] || fail "no unityVersion in .github/ci/upm-ci.json"
TAG="$IMAGE:$UNITY_VERSION"

# Same hash the workflow compares against, so a successful build here means the
# next CI run reuses this image instead of rebuilding it.
# Only what goes into the image counts, so every package repo agrees on it.
ci_sources_hash() {
    git ls-files -s .github/ci/docker .github/ci/scripts \
        .github/ci/unity-assets .github/ci/unity-project-template | sha256sum | cut -d' ' -f1
}

# host.docker.internal only resolves inside containers.
to_host_url() { printf '%s' "${1/host.docker.internal/localhost}"; }

SONAR_CONTAINER_URL="$(sed -n 's/.*"hostUrl"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
    .github/ci/upm-ci.json | head -n1)"
SONAR_CONTAINER_URL="${SONAR_CONTAINER_URL:-http://host.docker.internal:9000}"
SONAR_HOST_URL="$(to_host_url "$SONAR_CONTAINER_URL")"

# compose <file> <args...>
compose() {
    local file="$1"; shift
    if docker compose version >/dev/null 2>&1; then
        docker compose -f "$file" "$@"
    elif command -v docker-compose >/dev/null 2>&1; then
        docker-compose -f "$file" "$@"
    else
        fail "docker compose is not available; install the compose plugin"
    fi
}

# ------------------------------------------------------------------- steps ---

step_check() {
    step "Checking the machine"

    command -v docker >/dev/null 2>&1 || fail "docker is not installed"
    docker info >/dev/null 2>&1 \
        || fail "cannot talk to the docker daemon as $(id -un): add the user to the 'docker' group (then re-login or 'newgrp docker'), or run as root"
    ok "docker usable as $(id -un)"

    local server_version major minor
    server_version="$(docker version --format '{{.Server.Version}}' 2>/dev/null || echo 0.0)"
    major="${server_version%%.*}"
    minor="${server_version#*.}"; minor="${minor%%.*}"
    if [ "${major:-0}" -gt 20 ] || { [ "${major:-0}" -eq 20 ] && [ "${minor:-0}" -ge 10 ]; }; then
        ok "docker $server_version supports --add-host=host-gateway"
    else
        fail "docker $server_version is too old; host-gateway needs 20.10+"
    fi

    local root_dir free_gb
    root_dir="$(docker info -f '{{.DockerRootDir}}' 2>/dev/null || echo /var/lib/docker)"
    free_gb="$(df -Pk "$root_dir" | awk 'NR==2 {print int($4 / 1048576)}')"
    if [ "${free_gb:-0}" -ge 30 ]; then
        ok "${free_gb}G free on $root_dir"
    else
        warn "${free_gb}G free on $root_dir -- the Unity image alone needs around 15G"
    fi

    local tool
    for tool in git sed awk sha256sum curl df flock; do
        command -v "$tool" >/dev/null 2>&1 || fail "missing host tool: $tool"
    done
    ok "host tooling present (node, npm and jq only run inside the image)"

    if systemctl list-units --type=service --all 2>/dev/null | grep -q 'actions\.runner\.'; then
        ok "a GitHub Actions runner service is installed"
        note "its labels must include: self-hosted, linux"
    else
        warn "no actions.runner.* service found"
        note "register the runner with the 'self-hosted' and 'linux' labels"
    fi
}

step_dirs() {
    step "Preparing $UNITY_CI_ROOT"

    local owner
    owner="$(id -un):$(id -gn)"
    if mkdir -p "$LICENSE_DIR" "$CACHE_DIR" 2>/dev/null; then
        ok "$UNITY_CI_ROOT ready"
    else
        as_root mkdir -p "$LICENSE_DIR" "$CACHE_DIR"
        as_root chown -R "$owner" "$UNITY_CI_ROOT"
        ok "created $UNITY_CI_ROOT (owner $owner)"
    fi

    [ -w "$CACHE_DIR" ] \
        || fail "$CACHE_DIR is not writable by $(id -un); the pipeline caches Unity's Library there"
    ok "cache writable at $CACHE_DIR"
}

step_image() {
    step "Building $TAG"

    local wanted current
    wanted="$(ci_sources_hash)"
    current="$(docker image inspect -f '{{index .Config.Labels "upm-ci.sources"}}' "$TAG" 2>/dev/null || true)"
    if [ "$current" = "$wanted" ]; then
        ok "$TAG already matches .github/ci"
        return
    fi

    note "pulls the Unity editor image; 15-20 minutes the first time"
    IMAGE="$IMAGE" UNITY_VERSION="$UNITY_VERSION" IMAGE_LABEL="$wanted" \
        .github/ci/docker/build.sh
    ok "built $TAG"
}

step_license() {
    step "Unity license"

    if [ -f "$LICENSE_FILE" ]; then
        [ -r "$LICENSE_FILE" ] || fail "$LICENSE_FILE is not readable by $(id -un)"
        ok "license present at $LICENSE_FILE"
        return
    fi

    warn "no license at $LICENSE_FILE"
    docker image inspect "$TAG" >/dev/null 2>&1 \
        || fail "build the image first (step 'image') so the licensing client can run"
    [ -t 0 ] || fail "activation needs a terminal to ask for the Unity ID credentials"

    # Unity no longer issues manual (.alf/.ulf) activations for Personal, so the
    # seat is activated online from inside the image with the Unity ID. A Google
    # or other SSO account needs a Unity ID password set at https://id.unity.com.
    note "activating a Personal seat for this machine with your Unity ID"
    local user pass
    read -rp "       Unity ID email: " user
    read -rsp "       Unity ID password: " pass; printf '\n'
    mkdir -p "$LICENSE_DIR"
    docker run --rm -i --hostname "$CONTAINER_HOSTNAME" \
        -v "$LICENSE_DIR:$CONTAINER_LICENSE_DIR" \
        -e UNITY_USER="$user" -e UNITY_PASS="$pass" \
        --entrypoint bash "$TAG" -c '
            client=/opt/unity/Editor/Data/Resources/Licensing/Client/Unity.Licensing.Client
            "$client" --activate-all --include-personal \
                --username "$UNITY_USER" --password "$UNITY_PASS"
            "$client" --showEntitlements | grep -q "com.unity.editor.headless"'
    [ -f "$LICENSE_FILE" ] || fail "activation produced no $LICENSE_FILE"
    as_root chown -R "$(id -u):$(id -g)" "$LICENSE_DIR" 2>/dev/null || true
    ok "activated; license at $LICENSE_FILE"
}

step_registry() {
    step "npm registry (Verdaccio)"

    [ -f "$REGISTRY_COMPOSE" ] || fail "no $REGISTRY_COMPOSE in this repo"

    # REGISTRY_STORAGE=/path keeps the registry data on that directory (e.g. a
    # USB disk). Refuse to start unless it is a real mount point owned by the
    # Verdaccio user: otherwise docker would silently create the directory on
    # the system disk and the packages would be split across two places.
    if [ -n "${REGISTRY_STORAGE:-}" ]; then
        mountpoint -q "$REGISTRY_STORAGE" \
            || fail "$REGISTRY_STORAGE is not a mount point (is the USB disk plugged in and mounted?)"
        as_root chown -R 10001:65533 "$REGISTRY_STORAGE"
        ok "registry data on $REGISTRY_STORAGE"
    fi
    compose "$REGISTRY_COMPOSE" up -d

    local host_url deadline
    host_url="$(to_host_url "$UPM_REGISTRY")"
    deadline=$(( $(date +%s) + 60 ))
    until curl -fsS --max-time 5 "$host_url/-/ping" >/dev/null 2>&1; do
        if [ "$(date +%s)" -ge "$deadline" ]; then
            warn "no answer from $host_url after 60s"
            note "check the log with: docker compose -f $REGISTRY_COMPOSE logs -f"
            return 0
        fi
        sleep 3
    done
    ok "up at $host_url"

    if docker run --rm --add-host=host.docker.internal:host-gateway --entrypoint curl "$TAG" \
            -fsS --max-time 5 "$UPM_REGISTRY" >/dev/null 2>&1; then
        ok "reachable from a container at $UPM_REGISTRY"
    else
        warn "containers cannot reach $UPM_REGISTRY"
        note "if Verdaccio listens only on 127.0.0.1, bind it to 0.0.0.0 or publish its port"
        note "otherwise set the UPM_REGISTRY repo variable to a URL the container can resolve"
    fi
}

# Creates the single publisher account Verdaccio allows (max_users: 1) and
# prints the token to store as the UPM_TOKEN secret. Re-running it with the
# same password just logs in again and prints a fresh token.
step_registry_user() {
    step "Registry publisher account"

    local host_url user pass reply token
    host_url="$(to_host_url "$UPM_REGISTRY")"
    curl -fsS --max-time 5 "$host_url/-/ping" >/dev/null 2>&1 \
        || fail "no registry at $host_url -- run the 'registry' step first"

    user="${UPM_USER:-ci}"
    if [ -n "${UPM_PASSWORD:-}" ]; then
        pass="$UPM_PASSWORD"
    else
        read -rsp "       password for registry user '$user': " pass; printf '\n'
    fi
    [ -n "$pass" ] || fail "empty password"

    reply="$(curl -sS --max-time 10 -X PUT "$host_url/-/user/org.couchdb.user:$user" \
        -H 'Content-Type: application/json' \
        -d "$(printf '{"name":"%s","password":"%s"}' "$user" "$pass")")"
    token="$(printf '%s' "$reply" | sed -n 's/.*"token"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
    [ -n "$token" ] || fail "no token in the registry reply: $reply"

    ok "user '$user' ready"
    printf '\n  Store this as the UPM_TOKEN repository secret (and export it for publish-all):\n\n'
    printf '    %s\n\n' "$token"
}

step_publish_all() {
    step "Publishing every package version to $UPM_REGISTRY"

    [ -n "${UPM_TOKEN:-}" ] || fail "UPM_TOKEN is not set -- run 'registry-user' first and export its token"
    UPM_REGISTRY="$(to_host_url "$UPM_REGISTRY")" UPM_TOKEN="$UPM_TOKEN" \
        "$script_dir/scripts/publish-all.sh" "${PACKAGES_ROOT:-$(dirname "$repo_root")}"
}

# A personal GitHub account cannot share a runner between repos, so every
# package repo gets its own runner service, all on this machine. They take
# turns through the host lock the workflow holds around the pipeline.
#
#   RUNNER_REPOS="victormb19/MVVM victormb19/GameUI" setup-machine.sh runners
#
# The registration token comes from `gh` (logged in with admin on the repos)
# or, without it, is asked for: Settings > Actions > Runners > New runner.
step_runners() {
    step "GitHub Actions runners"

    local root="${RUNNERS_ROOT:-$HOME/actions-runners}"
    local version="${RUNNER_VERSION:-}"
    local repos="${RUNNER_REPOS:-victormb19/MVVM victormb19/GameBackEnd victormb19/GameUI victormb19/PlayFab victormb19/TestCore victormb19/NetTestKit}"
    local tarball repo name dir token

    if [ -z "$version" ]; then
        version="$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest \
            | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\([^"]*\)".*/\1/p' | head -n1)"
        [ -n "$version" ] || fail "cannot find the latest actions/runner release; set RUNNER_VERSION"
    fi
    mkdir -p "$root"
    tarball="$root/actions-runner-linux-x64-$version.tar.gz"
    if [ ! -f "$tarball" ]; then
        curl -fsSL -o "$tarball" \
            "https://github.com/actions/runner/releases/download/v$version/actions-runner-linux-x64-$version.tar.gz"
    fi
    ok "runner $version"

    for repo in $repos; do
        name="${repo#*/}"
        dir="$root/$name"
        if [ -f "$dir/.runner" ]; then
            ok "$repo already has a runner in $dir"
            continue
        fi
        if systemctl list-units --type=service --all 2>/dev/null \
                | grep -q "actions\.runner\.${repo%%/*}-$name\."; then
            ok "$repo already has a runner service (registered elsewhere)"
            continue
        fi

        token=""
        if command -v gh >/dev/null 2>&1; then
            token="$(gh api -X POST "repos/$repo/actions/runners/registration-token" --jq .token 2>/dev/null || true)"
        fi
        if [ -z "$token" ]; then
            note "registration token for $repo (Settings > Actions > Runners > New runner):"
            read -r -s -p "       token: " token; printf '\n'
        fi
        [ -n "$token" ] || fail "no registration token for $repo"

        mkdir -p "$dir"
        tar -xzf "$tarball" -C "$dir"
        (cd "$dir" && ./config.sh --unattended --replace \
            --url "https://github.com/$repo" --token "$token" \
            --name "$(hostname)-$name" --labels unity --work _work)
        (cd "$dir" && as_root ./svc.sh install "$(id -un)" && as_root ./svc.sh start)
        ok "$repo runner registered and started"
    done
}

step_sonarqube() {
    step "SonarQube"

    [ -f "$SONAR_COMPOSE" ] || fail "no $SONAR_COMPOSE in this repo"

    # Elasticsearch, inside SonarQube, refuses to start below this.
    local required=524288 current
    current="$(sysctl -n vm.max_map_count 2>/dev/null || echo 0)"
    if [ "${current:-0}" -lt "$required" ]; then
        note "raising vm.max_map_count from $current to $required"
        as_root sysctl -w "vm.max_map_count=$required" >/dev/null
        printf 'vm.max_map_count=%s\n' "$required" \
            | as_root tee /etc/sysctl.d/99-sonarqube.conf >/dev/null
        ok "vm.max_map_count set and persisted"
    else
        ok "vm.max_map_count is $current"
    fi

    compose "$SONAR_COMPOSE" up -d
    note "the server needs a couple of minutes on first boot"

    local deadline status
    deadline=$(( $(date +%s) + 420 ))
    while :; do
        status="$(curl -fsS --max-time 5 "$SONAR_HOST_URL/api/system/status" 2>/dev/null \
            | sed -n 's/.*"status"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
        [ "$status" = "UP" ] && break
        if [ "$(date +%s)" -ge "$deadline" ]; then
            warn "server still not UP (last status: ${status:-no answer})"
            note "check the log with: docker compose -f $SONAR_COMPOSE logs -f sonarqube"
            return 0
        fi
        sleep 10
    done
    ok "up at $SONAR_HOST_URL"

    if ! docker image inspect "$TAG" >/dev/null 2>&1; then
        note "build the image to also check reachability from a container"
    elif docker run --rm --add-host=host.docker.internal:host-gateway --entrypoint curl "$TAG" \
            -fsS --max-time 5 "$SONAR_CONTAINER_URL/api/system/status" >/dev/null 2>&1; then
        ok "reachable from a container at $SONAR_CONTAINER_URL"
    else
        warn "containers cannot reach $SONAR_CONTAINER_URL"
        note "port 9000 must not be bound to 127.0.0.1 only (see SONAR_BIND in the compose file)"
    fi
}

step_sonar_config() {
    step "Sonar quality criteria"

    if [ -z "${SONAR_ADMIN_TOKEN:-}" ] && [ -z "${SONAR_ADMIN_PASSWORD:-}" ]; then
        warn "no admin credentials, skipping"
        note "1. open $SONAR_HOST_URL and log in as admin/admin (it asks for a new password)"
        note "2. My Account > Security > generate a User Token"
        note "3. re-run:  SONAR_ADMIN_TOKEN=squ_xxx $0 sonar-config"
        note ""
        note "While you are there, generate a second token for the pipeline and"
        note "store it as the SONAR_TOKEN secret of the repository."
        return 0
    fi

    # Run inside the image so the host needs neither jq nor curl, and so that
    # host.docker.internal resolves exactly as it will during a real analysis.
    docker run --rm \
        --add-host=host.docker.internal:host-gateway \
        -v "$PWD:/workspace" \
        -w /workspace \
        -e SONAR_ADMIN_TOKEN="${SONAR_ADMIN_TOKEN:-}" \
        -e SONAR_ADMIN_PASSWORD="${SONAR_ADMIN_PASSWORD:-}" \
        -e SONAR_URL="$SONAR_CONTAINER_URL" \
        --entrypoint bash "$TAG" \
        .github/ci/sonar/apply-quality.sh
    ok "quality gate, profile and custom rules applied"
}

run_pipeline() {
    docker run --rm \
        --add-host=host.docker.internal:host-gateway \
        -v "$PWD:/workspace" \
        --hostname "$CONTAINER_HOSTNAME" \
        -v "$LICENSE_DIR:$CONTAINER_LICENSE_DIR" \
        -v "$CACHE_DIR:/cache" \
        -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
        -e UPM_REGISTRY="$UPM_REGISTRY" \
        -e UPM_TOKEN="${UPM_TOKEN:-}" \
        -e UPM_DRY_RUN="${UPM_DRY_RUN:-0}" \
        -e SONAR_TOKEN="${SONAR_TOKEN:-}" \
        "$TAG" \
        pipeline.sh "$@"
}

step_verify() {
    [ -f "$LICENSE_FILE" ] || fail "no license at $LICENSE_FILE -- run the 'license' step first"

    local stages=(pack smoke test)
    if [ -n "${SONAR_TOKEN:-}" ]; then
        stages+=(sonar)
    fi
    stages+=(validate)

    step "Running the pipeline (${stages[*]})"
    [ -n "${SONAR_TOKEN:-}" ] || note "set SONAR_TOKEN to include the sonar stage"
    note "the first run populates the Unity Library caches and is the slow one"
    run_pipeline "${stages[@]}"
    ok "pipeline finished -- results in $PWD/artifacts"
}

step_publish_dry() {
    step "Publish rehearsal (--dry-run)"

    [ -f "$LICENSE_FILE" ] || fail "no license at $LICENSE_FILE -- run the 'license' step first"
    [ -n "${UPM_TOKEN:-}" ] || warn "UPM_TOKEN is not set; this only works on an open registry"
    UPM_DRY_RUN=1 run_pipeline pack publish
    ok "dry run finished -- nothing was written to the registry"
}

step_summary() {
    step "Summary"

    printf '  image     %s\n' "$TAG"
    printf '  license   %s\n' "$LICENSE_FILE"
    printf '  cache     %s\n' "$CACHE_DIR"
    printf '  registry  %s\n' "$UPM_REGISTRY"
    printf '  sonarqube %s  (%s from a container)\n' "$SONAR_HOST_URL" "$SONAR_CONTAINER_URL"
    printf '\n'
    printf '  Still to configure on GitHub (Settings > Secrets and variables > Actions):\n'
    printf '\n'
    printf '    secret    SONAR_TOKEN    analysis token from %s\n' "$SONAR_HOST_URL"
    printf '    secret    UPM_TOKEN      publish token from:  %s registry-user\n' "$0"
    printf '    variable  UPM_REGISTRY   only if it differs from %s\n' "$UPM_REGISTRY"
    printf '\n'
    printf '  The workflow is gated off until you say so. With the runner online, do a\n'
    printf '  manual run first (Actions > CI > Run workflow, which bypasses the gate),\n'
    printf '  and once it is green add the variable CI_ENABLED = true to let pushes and\n'
    printf '  pull requests trigger it.\n'
    printf '\n'
    printf '  Analysis criteria live in .github/ci/sonar/quality.json. After editing it:\n'
    printf '\n'
    printf '    SONAR_ADMIN_TOKEN=squ_xxx %s sonar-config\n' "$0"
    printf '\n'
    printf '  The self-hosted runner must carry the "self-hosted" and "linux" labels,\n'
    printf '  which is what the workflow targets with runs-on: [self-hosted, linux].\n'
    printf '\n'
    printf '  Other package repos on this machine reuse this same image: they carry an\n'
    printf '  identical copy of .github/ci (bar upm-ci.json, plugins and quality.json)\n'
    printf '  and of .github/workflows/ci.yml, plus a runner of their own:\n'
    printf '\n'
    printf '    %s runners\n' "$0"
}

# ---------------------------------------------------------------- dispatch ---

steps=("$@")
if [ "${#steps[@]}" -eq 0 ]; then
    steps=(check dirs image license registry sonarqube sonar-config verify summary)
fi

for name in "${steps[@]}"; do
    case "$name" in
        check|dirs|image|license|registry|sonarqube|verify|runners|summary) ;;
        sonar-config|publish-dry|registry-user|publish-all) ;;
        *) fail "unknown step '$name'" ;;
    esac
done

for name in "${steps[@]}"; do
    case "$name" in
        sonar-config)  step_sonar_config ;;
        publish-dry)   step_publish_dry ;;
        registry-user) step_registry_user ;;
        publish-all)   step_publish_all ;;
        *)            "step_$name" ;;
    esac
done

printf '\n%sDone.%s\n' "$BOLD" "$OFF"
