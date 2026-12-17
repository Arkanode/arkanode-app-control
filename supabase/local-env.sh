#!/bin/sh
# Only publishable settings go to stdout. Never source the complete CLI status.
set -eu
cd "$(dirname "$0")/.."
unset SUPABASE_STACK
case "$*" in
  dev) set -- ;;
  device) set -- --stack arkanode-app-control-device ;;
  *) echo "Usage: $0 dev|device" >&2; exit 2 ;;
esac

status=$(supabase status --output-format json "$@")
url=$(printf '%s' "$status" | jq -er '
  select(.lifecycle == "running" and .config_drift.status == "unchanged" and .env.MAILPIT_URL == null)
  | .env.API_URL | select(test("^http://127[.]0[.]0[.]1:[0-9]+$"))') ||
  { echo "Start the requested stack on loopback with the current configuration and bundled mail capture off." >&2; exit 1; }
key=$(printf '%s' "$status" | jq -er '.env.PUBLISHABLE_KEY | select(test("^sb_publishable_[A-Za-z0-9_-]+$"))') ||
  { echo "Expected a local publishable key." >&2; exit 1; }
unset status

get_local() {
  curl --noproxy '*' --fail --silent --show-error --max-time 8 -H "apikey: $key" "$url$1"
}

auth=$(get_local /auth/v1/settings)
printf '%s' "$auth" | jq -e '.disable_signup == true and .external.email == true and .mailer_autoconfirm == false' >/dev/null ||
  { echo "Unexpected Auth settings for App Control." >&2; exit 1; }
get_local /rest/v1/ | jq -e '.paths | type == "object"' >/dev/null ||
  { echo "The local Data API did not return its schema." >&2; exit 1; }
printf 'SUPABASE_URL=%s\nSUPABASE_PUBLISHABLE_KEY=%s\n' "$url" "$key"
