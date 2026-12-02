#!/usr/bin/env bash
# Read-only GET against the Fabric REST API (api.fabric.microsoft.com), with the
# Azure CLI token, running `az login` for you if the cached session cannot mint
# one (see "Azure CLI login preflight" below). Prints the response body as-is,
# so pipe it to jq.
#
# WHY THIS AND NOT `az rest`. This script exists so one permission rule,
# Bash(scripts/data/fabric-get.sh *), can let an agent read Fabric unattended.
# No rule on `az rest` can do that safely, for two reasons:
#   - `az rest` keeps the LAST --method it is given, so a rule for
#     `az rest --method get *` also approves a command that appends
#     `--method post`.
#   - --resource attaches the token to whatever --url names, so even a real
#     GET can hand a Fabric token to another host.
# Here the method is always GET, nothing else is sent (no body, no headers but
# the bearer), the host is pinned, and the only input is one path. Keep it that
# way: a flag that changes the method, the host or the headers would make the
# rule unsafe again. Writes stay on `az rest`, where they prompt.
#
# THE PATH. Relative to /v1, with or without the leading /v1 or /, or a full
# URL on https://api.fabric.microsoft.com/ — so a continuationUri from a paged
# list response can be passed straight back. Any other host is refused.
# {workspace} is replaced with the workspace GUID for the active environment,
# read from .env's <ENV>_PBI_WORKSPACE_ID, as dax.sh reads it.
#
# .env keys (optional — only {workspace} and the login need them):
#   PBI_WORKSPACE_ID      workspace GUID, <ENV>_-prefixed per environment
#   ENV_DEFAULT           environment used when -E and FAB_ENV are both unset
#   AZURE_TENANT_ID       passed to `az login` when set
#
# Usage:
#   scripts/data/fabric-get.sh 'workspaces/{workspace}/items?type=DataPipeline'
#   scripts/data/fabric-get.sh -E dev 'workspaces/{workspace}/git/status'
#   scripts/data/fabric-get.sh /v1/workspaces/<guid>/items/<guid>/jobs/instances
#   scripts/data/fabric-get.sh -l                 # workspaces you can see
#
# Deployment assumption: this script lives at <repo>/scripts/data/fabric-get.sh
# so SCRIPT_DIR/../.. resolves to the repo root containing .env.

set -euo pipefail

for tool in curl jq; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: $tool not found on PATH" >&2
        exit 1
    fi
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
ENV_FILE="$REPO_ROOT/.env"

# Print the header block: line 2 through the first blank line.
for arg in "$@"; do
    case "$arg" in
        -h|--help) sed -n '2,/^$/p' "${BASH_SOURCE[0]}"; exit 0 ;;
    esac
done

# Extract values without sourcing (.env may contain entries bash would choke on).
# A missing .env reads as every key empty: only {workspace} needs one.
env_value() {
    [[ -f "$ENV_FILE" ]] || return 0
    { grep -E "^$1=" "$ENV_FILE" || true; } | head -n 1 | cut -d '=' -f 2- | tr -d '\r'
}

cfg_value() {
    if [[ -n "${ENVNAME:-}" ]]; then
        local v
        v=$(env_value "${ENVNAME}_$1")
        if [[ -n "$v" ]]; then printf '%s' "$v"; return 0; fi
    fi
    env_value "$1"
}

# --- Azure CLI login preflight ------------------------------------------------
# Same as dax.sh's: probe the exact audience, and log in interactively when it
# cannot be minted. SKIP_AZ_LOGIN=1 suppresses the prompt.
ensure_az_login() {
    local resource="$1"
    local scope="${resource%/}/.default"

    if ! command -v az >/dev/null 2>&1; then
        echo "error: az not found on PATH" >&2
        echo "hint: winget install Microsoft.AzureCLI" >&2
        exit 1
    fi

    if az account get-access-token --resource "$resource" -o none 2>/dev/null; then
        return 0
    fi

    if [[ "${SKIP_AZ_LOGIN:-0}" == "1" ]]; then
        echo "warning: no Azure CLI token for $resource, and SKIP_AZ_LOGIN=1" >&2
        return 0
    fi

    local tenant="${AZURE_TENANT_ID:-}"
    if [[ -z "$tenant" ]]; then
        tenant=$(env_value AZURE_TENANT_ID)
    fi
    local tenant_args=()
    if [[ -n "$tenant" ]]; then
        tenant_args=(--tenant "$tenant")
    fi

    echo "note: no Azure CLI token for $resource — starting interactive login" >&2
    if ! az login --allow-no-subscriptions --scope "$scope" \
            ${tenant_args+"${tenant_args[@]}"} -o none >&2; then
        echo "error: az login failed" >&2
        exit 1
    fi
    if ! az account get-access-token --resource "$resource" -o none 2>/dev/null; then
        echo "error: az login succeeded but still no token for $resource" >&2
        exit 1
    fi
}

RESOURCE="https://api.fabric.microsoft.com"
HOST="https://api.fabric.microsoft.com"

TARGET=""
ENVNAME=""
LIST=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        -E) ENVNAME="$2"; shift 2 ;;
        -l) LIST=1; shift ;;
        -h|--help) shift ;;   # already handled above
        -*) echo "error: unknown flag '$1' (expected -E, -l or -h)" >&2; exit 1 ;;
        *)
            if [[ -n "$TARGET" ]]; then
                echo "error: one path only (got '$TARGET' and '$1')" >&2
                exit 1
            fi
            TARGET="$1"; shift ;;
    esac
done

if [[ "$LIST" -eq 1 ]]; then
    [[ -z "$TARGET" ]] || { echo "error: -l takes no path" >&2; exit 1; }
    TARGET="workspaces"
fi
if [[ -z "$TARGET" ]]; then
    echo "error: no path given (try -h)" >&2
    exit 1
fi

if [[ -z "$ENVNAME" ]]; then ENVNAME="${FAB_ENV:-}"; fi
if [[ -z "$ENVNAME" ]]; then ENVNAME=$(env_value ENV_DEFAULT); fi
ENVNAME="${ENVNAME^^}"

if [[ "$TARGET" == *"{workspace}"* ]]; then
    WORKSPACE=$(cfg_value PBI_WORKSPACE_ID)
    if [[ ! "$WORKSPACE" =~ ^[0-9a-fA-F-]{36}$ ]]; then
        echo "error: {workspace} needs ${ENVNAME:+${ENVNAME}_}PBI_WORKSPACE_ID in $ENV_FILE" >&2
        exit 1
    fi
    TARGET="${TARGET//\{workspace\}/$WORKSPACE}"
fi

# Whitespace, control characters, quotes and backslashes have no place in a
# Fabric path, and refusing them keeps the URL one curl argument with nothing
# to reinterpret.
BAD_RE='[[:space:][:cntrl:]"\\]'
if [[ "$TARGET" =~ $BAD_RE ]]; then
    echo "error: the path holds whitespace, a quote or a backslash: '$TARGET'" >&2
    exit 1
fi

# The trailing slash in the full-URL pattern is load-bearing: without it
# https://api.fabric.microsoft.com.example.com/ or ...microsoft.com@host/
# would pass, and the token would go there.
case "$TARGET" in
    "$HOST"/*) URL="$TARGET" ;;
    *://*)
        echo "error: only $HOST/ is allowed, not '$TARGET'" >&2
        exit 1 ;;
    /v1/*) URL="$HOST$TARGET" ;;
    v1/*) URL="$HOST/$TARGET" ;;
    /*) URL="$HOST/v1$TARGET" ;;
    *) URL="$HOST/v1/$TARGET" ;;
esac

ensure_az_login "$RESOURCE"
TOKEN=$(az account get-access-token --resource "$RESOURCE" --query accessToken -o tsv)

# The bearer reaches curl in a config block on stdin, never as an argument: a
# command line is readable by other processes. -g turns off curl's URL
# globbing, so {} and [] in a query string go out as written.
OUT=$(printf 'header = "Authorization: Bearer %s"\n' "$TOKEN" \
    | curl -sS -g -w '\n%{http_code}' --config - --url "$URL")
HTTP="${OUT##*$'\n'}"
OUT="${OUT%$'\n'*}"

if [[ "$HTTP" != 2* ]]; then
    echo "error: GET $URL returned HTTP $HTTP" >&2
    jq -r '[.errorCode, .message] | map(select(. != null)) | join(": ")' <<<"$OUT" >&2 2>/dev/null \
        || printf '%s\n' "$OUT" >&2
    exit 1
fi

if [[ "$LIST" -eq 1 ]]; then
    jq -r '.value[] | [.id, .type, .displayName] | @tsv' <<<"$OUT" | column -t -s $'\t'
    if [[ "$(jq -r '.continuationUri // empty' <<<"$OUT")" != "" ]]; then
        echo "note: more workspaces exist — pass .continuationUri back to read the next page" >&2
    fi
    exit 0
fi

printf '%s\n' "$OUT"
