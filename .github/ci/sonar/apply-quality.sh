#!/usr/bin/env bash
# Applies .github/ci/sonar/quality.json to the SonarQube server: quality gate,
# quality profile, custom rules built from templates, and the association of
# both with this project. Idempotent -- re-run it after every edit.
#
#   SONAR_ADMIN_TOKEN=squ_xxx .github/ci/sonar/apply-quality.sh
#   SONAR_ADMIN_PASSWORD=... SONAR_URL=http://localhost:9000 ... apply-quality.sh
#
# Needs curl and jq. The CI image has both, so setup-machine.sh runs this inside
# a container and the host needs nothing installed.
#
# The analysis scope (sonar.exclusions and friends) is NOT applied here: the
# pipeline passes it to the scanner straight from the same quality.json, so the
# repo stays the single source of truth for it.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/../../.." && pwd)"

CONFIG="${UPM_CI_CONFIG:-$repo_root/.github/ci/upm-ci.json}"
QUALITY="${SONAR_QUALITY_FILE:-$repo_root/.github/ci/sonar/quality.json}"

# ------------------------------------------------------------------ output ---

info() { printf '  %s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
warn() { printf '  [!] %s\n' "$*" >&2; }
die()  { printf '  [x] %s\n' "$*" >&2; exit 1; }

for tool in curl jq; do
    command -v "$tool" >/dev/null 2>&1 || die "missing tool: $tool"
done
[ -f "$CONFIG" ]  || die "no CI config at $CONFIG"
[ -f "$QUALITY" ] || die "no quality file at $QUALITY"

SONAR_URL="${SONAR_URL:-$(jq -r '.sonar.hostUrl // "http://host.docker.internal:9000"' "$CONFIG")}"
SONAR_URL="${SONAR_URL%/}"
PROJECT_KEY="$(jq -r '.sonar.projectKey // empty' "$CONFIG")"
PROJECT_NAME="$(jq -r '.sonar.projectName // empty' "$CONFIG")"
[ -n "$PROJECT_KEY" ] || die "sonar.projectKey missing from $CONFIG"
[ -n "$PROJECT_NAME" ] || PROJECT_NAME="$PROJECT_KEY"

if [ -n "${SONAR_ADMIN_TOKEN:-}" ]; then
    AUTH="$SONAR_ADMIN_TOKEN:"
elif [ -n "${SONAR_ADMIN_PASSWORD:-}" ]; then
    AUTH="admin:$SONAR_ADMIN_PASSWORD"
else
    die "set SONAR_ADMIN_TOKEN (preferred) or SONAR_ADMIN_PASSWORD"
fi

# --------------------------------------------------------------------- api ---

HTTP_BODY=""
HTTP_CODE=""

# call GET|POST <endpoint> [key=value ...]  -> 0 on 2xx/3xx, body in HTTP_BODY
call() {
    local method="$1" endpoint="$2"; shift 2
    local args=() kv
    for kv in "$@"; do args+=(--data-urlencode "$kv"); done
    [ "$method" = "GET" ] && args+=(-G)

    local raw
    raw="$(curl -sS -u "$AUTH" -X "$method" "${args[@]}" \
        -w $'\n%{http_code}' "$SONAR_URL/api/$endpoint" 2>/dev/null)" || {
        HTTP_CODE=000; HTTP_BODY=""; return 1
    }
    HTTP_CODE="${raw##*$'\n'}"
    HTTP_BODY="${raw%$'\n'*}"
    [ "${HTTP_CODE:-0}" -lt 400 ]
}

api_error() { printf '%s' "$HTTP_BODY" | jq -r '(.errors // [])[].msg' 2>/dev/null | tr '\n' ' '; }

# Succeeds when the call worked or failed only because the thing already exists.
call_idempotent() {
    if call "$@"; then
        return 0
    fi
    local message
    message="$(api_error)"
    case "$message" in
        *"already exists"*|*"already been taken"*|*"key already"*) return 0 ;;
        *) return 1 ;;
    esac
}

# ------------------------------------------------------------------ server ---

step "SonarQube at $SONAR_URL"

deadline=$(( $(date +%s) + ${SONAR_WAIT_SECONDS:-300} ))
until call GET system/status && [ "$(printf '%s' "$HTTP_BODY" | jq -r '.status // empty')" = "UP" ]; do
    [ "$(date +%s)" -lt "$deadline" ] || die "server is not UP (last status: ${HTTP_BODY:-no answer})"
    info "waiting for the server to come up..."
    sleep 10
done

call GET server/version || die "cannot read the server version -- are the credentials right?"
SERVER_VERSION="$HTTP_BODY"
SERVER_MAJOR="$(printf '%s' "$SERVER_VERSION" | sed -n 's/^\([0-9]\{1,\}\).*/\1/p')"
SERVER_MAJOR="${SERVER_MAJOR:-0}"
info "server $SERVER_VERSION"

if [ "${SERVER_MAJOR:-0}" -ge 10 ]; then
    P_CUSTOM_KEY=customKey; P_TEMPLATE_KEY=templateKey; P_DESCRIPTION=markdownDescription
else
    P_CUSTOM_KEY=custom_key; P_TEMPLATE_KEY=template_key; P_DESCRIPTION=markdown_description
    warn "server older than 10.x -- using the legacy parameter names"
fi

# ----------------------------------------------------------------- project ---

step "Project $PROJECT_KEY"
if call_idempotent POST projects/create "project=$PROJECT_KEY" "name=$PROJECT_NAME"; then
    info "project ready"
else
    die "cannot create the project: $(api_error)"
fi

# ------------------------------------------------------------ custom rules ---

step "Custom rules"

[ "$(jq '(.customRules // []) | length' "$QUALITY")" -gt 0 ] || info "none defined"

while IFS= read -r rule; do
    [ -n "$rule" ] || continue
    key="$(printf '%s' "$rule" | jq -r '.key')"
    template="$(printf '%s' "$rule" | jq -r '.templateKey')"
    name="$(printf '%s' "$rule" | jq -r '.name')"
    description="$(printf '%s' "$rule" | jq -r '.description // .name')"
    severity="$(printf '%s' "$rule" | jq -r '.severity // "MAJOR"')"
    # activate_rule and rules/create both want "a=1;b=2"
    params="$(printf '%s' "$rule" | jq -r '(.params // {}) | to_entries | map("\(.key)=\(.value)") | join(";")')"

    create_args=("$P_CUSTOM_KEY=$key" "$P_TEMPLATE_KEY=$template"
                 "name=$name" "$P_DESCRIPTION=$description" "severity=$severity")
    update_args=("key=${template%%:*}:$key" "name=$name"
                 "markdown_description=$description" "severity=$severity")
    if [ -n "$params" ]; then
        create_args+=("params=$params")
        update_args+=("params=$params")
    fi

    if call POST rules/create "${create_args[@]}"; then
        info "created $key"
    elif call POST rules/update "${update_args[@]}"; then
        # Already there: push the current definition over it.
        info "updated $key"
    else
        warn "could not create or update $key: $(api_error)"
    fi
done < <(jq -c '(.customRules // [])[]' "$QUALITY")

# --------------------------------------------------------------- profile ---

profile_name="$(jq -r '.qualityProfile.name // empty' "$QUALITY")"
language="$(jq -r '.qualityProfile.language // "cs"' "$QUALITY")"

if [ -n "$profile_name" ]; then
    step "Quality profile $profile_name ($language)"

    call_idempotent POST qualityprofiles/create "language=$language" "name=$profile_name" \
        || die "cannot create the profile: $(api_error)"

    call GET qualityprofiles/search "language=$language" "qualityProfile=$profile_name" \
        || die "cannot look the profile up: $(api_error)"
    profile_key="$(printf '%s' "$HTTP_BODY" | jq -r '.profiles[0].key // empty')"
    [ -n "$profile_key" ] || die "profile $profile_name not found after creating it"

    parent="$(jq -r '.qualityProfile.parent // empty' "$QUALITY")"
    if [ -n "$parent" ]; then
        if call POST qualityprofiles/change_parent \
                "language=$language" "qualityProfile=$profile_name" \
                "parentQualityProfile=$parent"; then
            info "inherits from $parent"
        else
            warn "cannot inherit from $parent: $(api_error)"
        fi
    fi

    while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        rule="$(printf '%s' "$entry" | jq -r '.rule')"
        if call POST qualityprofiles/deactivate_rule "key=$profile_key" "rule=$rule"; then
            info "off  $rule"
        else
            warn "cannot deactivate $rule: $(api_error)"
        fi
    done < <(jq -c '(.qualityProfile.deactivate // [])[]' "$QUALITY")

    while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        rule="$(printf '%s' "$entry" | jq -r '.rule')"
        severity="$(printf '%s' "$entry" | jq -r '.severity // empty')"
        params="$(printf '%s' "$entry" | jq -r '(.params // {}) | to_entries | map("\(.key)=\(.value)") | join(";")')"
        args=("key=$profile_key" "rule=$rule")
        [ -n "$severity" ] && args+=("severity=$severity")
        [ -n "$params" ] && args+=("params=$params")
        if call POST qualityprofiles/activate_rule "${args[@]}"; then
            info "on   $rule${severity:+ ($severity)}"
        else
            warn "cannot activate $rule: $(api_error)"
        fi
    done < <(jq -c '(.qualityProfile.activate // [])[]' "$QUALITY")

    # Custom rules only take effect once they are active in the profile.
    while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        key="$(printf '%s' "$entry" | jq -r '.key')"
        template="$(printf '%s' "$entry" | jq -r '.templateKey')"
        severity="$(printf '%s' "$entry" | jq -r '.severity // "MAJOR"')"
        rule="${template%%:*}:$key"
        if call POST qualityprofiles/activate_rule \
                "key=$profile_key" "rule=$rule" "severity=$severity"; then
            info "on   $rule ($severity, custom)"
        else
            warn "cannot activate $rule: $(api_error)"
        fi
    done < <(jq -c '(.customRules // [])[] | select(.activate != false)' "$QUALITY")

    if call POST qualityprofiles/add_project \
            "language=$language" "qualityProfile=$profile_name" "project=$PROJECT_KEY"; then
        info "assigned to $PROJECT_KEY"
    else
        warn "cannot assign the profile: $(api_error)"
    fi
fi

# ------------------------------------------------------------ quality gate ---

gate_name="$(jq -r '.qualityGate.name // empty' "$QUALITY")"

if [ -n "$gate_name" ]; then
    step "Quality gate $gate_name"

    call_idempotent POST qualitygates/create "name=$gate_name" \
        || die "cannot create the gate: $(api_error)"

    call GET qualitygates/show "name=$gate_name" || die "cannot read the gate: $(api_error)"
    gate_id="$(printf '%s' "$HTTP_BODY" | jq -r '.id // empty')"

    # Conditions are rewritten wholesale so the file is authoritative.
    while IFS= read -r condition_id; do
        [ -n "$condition_id" ] || continue
        call POST qualitygates/delete_condition "id=$condition_id" \
            || warn "cannot delete condition $condition_id: $(api_error)"
    done < <(printf '%s' "$HTTP_BODY" | jq -r '(.conditions // [])[].id')

    while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        metric="$(printf '%s' "$entry" | jq -r '.metric')"
        op="$(printf '%s' "$entry" | jq -r '.op // "GT"')"
        error="$(printf '%s' "$entry" | jq -r '.error')"
        args=("metric=$metric" "op=$op" "error=$error")
        if [ "${SERVER_MAJOR:-0}" -ge 10 ]; then
            args+=("gateName=$gate_name")
        else
            args+=("gateId=$gate_id")
        fi
        if call POST qualitygates/create_condition "${args[@]}"; then
            info "$metric $op $error"
        else
            warn "cannot set $metric: $(api_error)"
        fi
    done < <(jq -c '(.qualityGate.conditions // [])[]' "$QUALITY")

    if [ "${SERVER_MAJOR:-0}" -ge 10 ]; then
        call POST qualitygates/select "gateName=$gate_name" "projectKey=$PROJECT_KEY" \
            || warn "cannot assign the gate: $(api_error)"
    else
        call POST qualitygates/select "gateId=$gate_id" "projectKey=$PROJECT_KEY" \
            || warn "cannot assign the gate: $(api_error)"
    fi
    info "assigned to $PROJECT_KEY"
fi

step "Done"
info "project   $SONAR_URL/dashboard?id=$PROJECT_KEY"
info "profile   $SONAR_URL/profiles"
info "gate      $SONAR_URL/quality_gates"
info ""
info "The analysis scope in quality.json is passed to the scanner by the sonar"
info "stage; nothing else to do for it."
