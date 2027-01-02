#!/bin/bash
# Starts a throwaway copy of ThePit's server on this machine, runs a command, and takes it down again.
#   server.sh <folder with the server's files> <command...>
# The files are the iPhone app's: ios/LocalServer, docs/supabase and supabase/functions. SCHEMA can name another copy of schema.sql to test against, and MORE
# further files in docs/supabase to load after the usual ones, without their .sql. CALLS=yes starts the live channels too, which the newest files bring. Nothing here knows the real server.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$1" && pwd); shift
half() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
token() {
  local body; body="$(printf '{"alg":"HS256","typ":"JWT"}' | half).$(printf '{"role":"%s","iss":"supabase","exp":4102444800}' "$1" | half)"
  echo "$body.$(printf %s "$body" | openssl dgst -sha256 -hmac local-only-secret-that-is-long-enough-32 -binary | half)"
}
# Keys for the throwaway server only.
export ANON SERVICE; ANON=$(token anon); SERVICE=$(token service_role)
compose() { docker compose -f "$root/ios/LocalServer/docker-compose.yml" -f "$here/server.yml" "$@"; }
sql() { compose exec -T -e PGPASSWORD=local -e PGOPTIONS="-c client_min_messages=warning" db psql -qX -v ON_ERROR_STOP=1 -h localhost "$@"; }
wait_for() { for _ in $(seq 90); do [[ $(curl -s -o /dev/null -w '%{http_code}' "$1") =~ ^($2)$ ]] && return; sleep 1; done; echo "Never started: $1"; compose logs --tail 20; exit 1; }
if [[ -z ${KEEP:-} ]]; then trap 'compose down -v >/dev/null 2>&1' EXIT; fi

compose up -d --wait db >/dev/null 2>&1
sql -U supabase_admin -d postgres -c "alter role authenticator password 'local'; alter role supabase_auth_admin password 'local'; alter role supabase_storage_admin password 'local'"
if [[ -n ${CALLS:-} ]]; then
  # Calls are tried over the real live channels, which make their own tables when they start.
  sql -U supabase_admin -d postgres -c "create schema if not exists _realtime; alter schema _realtime owner to supabase_admin"
else
  # Live channels aren't run here. This is only the table and the one function their rules are written on.
  sql -U supabase_admin -d postgres -c "create schema if not exists realtime; create table if not exists realtime.messages (id bigserial, topic text, extension text, payload jsonb); alter table realtime.messages enable row level security; alter table realtime.messages owner to postgres; create or replace function realtime.topic() returns text language sql stable as 'select current_setting(''realtime.topic'', true)'; grant usage on schema realtime to postgres, authenticated"
fi
# One at a time where they prepare the same tables.
compose up -d gate mail auth >/dev/null 2>&1
wait_for localhost:54321/auth/v1/health 200
compose up -d >/dev/null 2>&1
wait_for localhost:54322/auth/v1/health 200
wait_for localhost:54321/storage/v1/status 200
if [[ -n ${CALLS:-} ]]; then
  # They start with the first question, and the rules below are about their table.
  for _ in $(seq 90); do
    curl -s -m 5 localhost:54321/realtime/v1/api/tenants/realtime-dev/health >/dev/null || true
    [[ $(sql -U postgres -tAc "select to_regclass('realtime.messages') is not null") == t ]] && break
    sleep 1
  done
fi
sql -U postgres < "${SCHEMA:-$root/docs/supabase/schema.sql}"
for file in function-quotas community-needs iphone-journal floor floor-extras ${MORE:-}; do sql -U postgres < "$root/docs/supabase/$file.sql"; done
wait_for localhost:54321/rest/v1/ 200
wait_for localhost:54321/functions/v1/sign-in 405
wait_for localhost:54321/functions/v1/delete-account 405
# The other copy makes these itself.
if [[ -z ${SCHEMA:-} ]]; then
  for bucket in avatars charts; do
    curl -sf localhost:54321/storage/v1/bucket -H "Authorization: Bearer $SERVICE" -H 'Content-Type: application/json' -d "{\"id\":\"$bucket\",\"name\":\"$bucket\",\"public\":true}" >/dev/null
  done
fi
LOCAL_SERVER=yes NEWER=${SCHEMA:+yes} NOTICES=$([[ " ${MORE:-} " == *" app-notifications "* ]] && echo yes) "$@"
