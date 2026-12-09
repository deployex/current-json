#!/bin/bash
# Builds current.json for a DeployEx-monitored application release, and signs it with
# Ed25519 when a private key is given. See action.yml for the inputs this reads from the
# environment, and the README for the current.json/current.json.sig shape DeployEx expects
# (guides/docs/yaml/README.md#signing-monitored-app-releases in deployex/deployex).
set -euo pipefail

: "${VERSION:?VERSION is required}"
: "${TARBALL_PATH:?TARBALL_PATH is required}"
APP_NAME="${APP_NAME:-}"
ENVIRONMENT="${ENVIRONMENT:-}"
OUTPUT_DIRECTORY="${OUTPUT_DIRECTORY:-.}"
PRE_COMMANDS="${PRE_COMMANDS:-[]}"
HOT_UPGRADE_CONFIG_CHANGE="${HOT_UPGRADE_CONFIG_CHANGE:-}"
SIGNING_KEY="${SIGNING_KEY:-}"

if [[ ! -f "$TARBALL_PATH" ]]; then
  echo "::error title=sign-release::tarball-path '${TARBALL_PATH}' does not exist" >&2
  exit 1
fi

if ! jq -e . >/dev/null 2>&1 <<<"$PRE_COMMANDS"; then
  echo "::error title=sign-release::pre-commands is not valid JSON: '${PRE_COMMANDS}'" >&2
  exit 1
fi

# A key that is only whitespace (a secret set to a single space or blank line, say)
# would pass a plain -n check and then fail inside openssl with a confusing low-level
# error - checked against a trimmed copy so that case gets the same clear warning as a
# genuinely empty one, while the untrimmed value is still what actually gets signed with,
# since PEM content's own newlines matter.
SIGNING_KEY_TRIMMED="$(printf '%s' "$SIGNING_KEY" | tr -d '[:space:]')"

# A signature says who wrote current.json, not where it belongs. DeployEx refuses a signed
# file whose app and env are not the application and the environment it reads it for, so
# a file signed for staging cannot be copied to production, nor from one application to
# another. Signing without them would produce a file that every DeployEx refuses.
if [[ -n "$SIGNING_KEY_TRIMMED" ]]; then
  if [[ -z "$APP_NAME" ]]; then
    echo "::error title=sign-release::app-name is required to sign: the name of the application in deployex.yaml, written into current.json as app" >&2
    exit 1
  fi
  if [[ -z "$ENVIRONMENT" ]]; then
    echo "::error title=sign-release::environment is required to sign: the account_name of deployex.yaml, the <env> of versions/<app>/<env>/, written into current.json as env" >&2
    exit 1
  fi
fi

CHECKSUM=$(sha256sum "$TARBALL_PATH" | awk '{print $1}')
# When the file is signed, in seconds since 1970. DeployEx refuses a signed current.json
# older than the release it deployed last, which is what putting an old file back is.
SIGNED_AT=$(date -u +%s)

JQ_ARGS=(--arg version "$VERSION" --arg checksum "$CHECKSUM" --argjson signed_at "$SIGNED_AT" --argjson pre_commands "$PRE_COMMANDS")
# shellcheck disable=SC2016 # these are jq variables, not shell ones - single quotes are intentional
FILTER='{version: $version, checksum: $checksum, signed_at: $signed_at, pre_commands: $pre_commands}'

# app and env come first in the file, where a reader looks for what it is for.
WHERE=""
if [[ -n "$APP_NAME" ]]; then
  JQ_ARGS+=(--arg app "$APP_NAME")
  WHERE="{app: \$app} + "
fi

if [[ -n "$ENVIRONMENT" ]]; then
  JQ_ARGS+=(--arg env "$ENVIRONMENT")
  WHERE="${WHERE}{env: \$env} + "
fi
FILTER="${WHERE}${FILTER}"

if [[ -n "$HOT_UPGRADE_CONFIG_CHANGE" ]]; then
  case "$HOT_UPGRADE_CONFIG_CHANGE" in
    true | false) ;;
    *)
      echo "::error title=sign-release::hot-upgrade-config-change must be \"true\" or \"false\", got '${HOT_UPGRADE_CONFIG_CHANGE}'" >&2
      exit 1
      ;;
  esac
  JQ_ARGS+=(--argjson hot_upgrade_config_change "$HOT_UPGRADE_CONFIG_CHANGE")
  FILTER="${FILTER} + {hot_upgrade_config_change: \$hot_upgrade_config_change}"
fi

mkdir -p "$OUTPUT_DIRECTORY"
CURRENT_JSON="${OUTPUT_DIRECTORY}/current.json"
SIGNATURE_FILE="${OUTPUT_DIRECTORY}/current.json.sig"

jq -n "${JQ_ARGS[@]}" "$FILTER" >"$CURRENT_JSON"

SIGNED=false
if [[ -n "$SIGNING_KEY_TRIMMED" ]]; then
  key=$(mktemp)
  trap 'shred -u "$key" 2>/dev/null || rm -f "$key"' EXIT
  printf '%s\n' "$SIGNING_KEY" >"$key"
  openssl pkeyutl -sign -rawin -inkey "$key" -in "$CURRENT_JSON" -out "$SIGNATURE_FILE"
  SIGNED=true
else
  echo "::warning title=sign-release::signing-key is empty - current.json was written unsigned. If this release was meant to be signed, check that the secret referenced by signing-key is actually set and non-empty."
fi

{
  echo "checksum=${CHECKSUM}"
  echo "signed-at=${SIGNED_AT}"
  echo "signed=${SIGNED}"
  echo "current-json-path=${CURRENT_JSON}"
} >>"$GITHUB_OUTPUT"

if [[ "$SIGNED" == true ]]; then
  echo "Wrote ${CURRENT_JSON} and ${SIGNATURE_FILE} (checksum ${CHECKSUM})"
else
  echo "Wrote ${CURRENT_JSON}, unsigned (checksum ${CHECKSUM}) - no signing-key given"
fi
