#!/bin/bash
# SCHEMA can name another copy of schema.sql to test against.
# Starts the throwaway server, runs the sync tests against it, and takes it down again. Needs Docker and nothing else.
set -euo pipefail
cd "$(dirname "$0")"
# KEEP=1 leaves the server up, for looking around. Take it down with: docker compose down -v
[ -n "${KEEP:-}" ] || trap 'docker compose down -v >/dev/null 2>&1' EXIT
docker compose up -d --wait db >/dev/null 2>&1
sql() { docker compose exec -T -e PGPASSWORD=local -e PGOPTIONS="-c client_min_messages=warning" db psql -qX -v ON_ERROR_STOP=1 -h localhost "$@"; }
sql -U supabase_admin -d postgres -c "alter role authenticator password 'local'; alter role supabase_auth_admin password 'local'; create schema if not exists _realtime; alter schema _realtime owner to supabase_admin"
docker compose up -d >/dev/null 2>&1
for _ in $(seq 60); do curl -sf localhost:54321/auth/v1/health >/dev/null && break; sleep 1; done
# Realtime makes its own tables when it first starts, and the access rules are about those.
for _ in $(seq 90); do
  curl -s -m 5 localhost:54321/realtime/v1/api/tenants/realtime-dev/health >/dev/null || true
  [ "$(sql -U postgres -tAc "select to_regclass('realtime.messages') is not null")" = t ] && break
  sleep 1
done
# File storage isn't part of these tests. This is only enough of it for the access rules to load.
sql -U supabase_admin -d postgres <<'SQL'
create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid);
create function storage.foldername(name text) returns text[] language sql immutable as $$ select (string_to_array(name, '/'))[1:array_length(string_to_array(name, '/'), 1) - 1] $$;
alter table storage.objects enable row level security;
alter table storage.buckets owner to postgres; alter table storage.objects owner to postgres;
grant all on schema storage to postgres;
SQL
sql -U postgres < "${SCHEMA:-../../docs/supabase/schema.sql}"
# Twice, because it says it can be run again.
for _ in 1 2; do cat ../../docs/supabase/{iphone-journal,live-channel-access,floor,app-notifications}.sql | sql -U postgres; done
sql -U postgres < owner.sql
until curl -sf localhost:54321/rest/v1/ >/dev/null; do sleep 1; done

# The app's files, minus the one thing Linux has no word for: pictures and file protection.
rm -rf Sources && mkdir Sources
app=../ThePit
cp $app/Ledger/{Ledger,Entries,PropAccount,Days,DayState}.swift $app/CheckIn/{CheckIn,Habit,Store,Sentence}.swift $app/Shared/{Clock,TradingDay}.swift $app/Sync/{Journal,Server,Sync}.swift $app/Calls/{Live,Line,CallServer,Calls}.swift $app/Notices/NoticeServer.swift $app/Floor/{FloorItems,FloorHome}.swift Sources/
sed -i -e '/^import UIKit/d' -e '/MARK: Charts/,/MARK: Days/{/private func chartFile/,/^    }/!d}' Sources/Ledger.swift
sed -i 's/\[\.atomic, \.completeFileProtectionUntilFirstUserAuthentication\]/.atomic/' Sources/*.swift
sed -i '1i #if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif' Sources/Server.swift
{ echo 'import Foundation'; sed -n '/^struct Secrets/,/^    @discardableResult/p' $app/Sync/Secrets.swift; echo '}'; echo 'extension Phrase { static func mine(_ text: String) -> Phrase { Phrase(text: text, answers: .setup) } }'
  echo 'extension URL { static var applicationSupportDirectory: URL { temporaryDirectory } }'
  echo 'extension Bundle { var appName: String { "ThePit" } }'; } > Sources/Shim.swift

docker run --rm --network host -v "$PWD":/work -w /work swift:6.2-noble swift test "$@"
