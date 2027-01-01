#!/bin/bash
# SCHEMA can name another copy of schema.sql to test against.
# Starts the throwaway server, runs the sync tests against it, and takes it down again. Needs Docker and nothing else.
set -euo pipefail
cd "$(dirname "$0")"
# KEEP=1 leaves the server up, for looking around. Take it down with: docker compose down -v
[ -n "${KEEP:-}" ] || trap 'docker compose down -v >/dev/null 2>&1' EXIT
docker compose up -d --wait db >/dev/null 2>&1
sql() { docker compose exec -T -e PGPASSWORD=local -e PGOPTIONS="-c client_min_messages=warning" db psql -qX -v ON_ERROR_STOP=1 -h localhost "$@"; }
sql -U supabase_admin -d postgres -c "alter role authenticator password 'local'; alter role supabase_auth_admin password 'local'; alter role supabase_storage_admin password 'local'; create schema if not exists _realtime; alter schema _realtime owner to supabase_admin"
docker compose up -d >/dev/null 2>&1
for _ in $(seq 60); do curl -sf localhost:54321/auth/v1/health >/dev/null && break; sleep 1; done
for _ in $(seq 60); do curl -sf localhost:54321/storage/v1/status >/dev/null && break; sleep 1; done
# Realtime makes its own tables when it first starts, and the access rules are about those.
for _ in $(seq 90); do
  curl -s -m 5 localhost:54321/realtime/v1/api/tenants/realtime-dev/health >/dev/null || true
  [ "$(sql -U postgres -tAc "select to_regclass('realtime.messages') is not null")" = t ] && break
  sleep 1
done
sql -U postgres < "${SCHEMA:-../../docs/supabase/schema.sql}"
# Twice, because it says it can be run again.
for _ in 1 2; do cat ../../docs/supabase/{iphone-journal,live-channel-access,floor,app-notifications}.sql | sql -U postgres; done
sql -U postgres < owner.sql
until curl -sf localhost:54321/rest/v1/ >/dev/null; do sleep 1; done

# The app's files, minus the one thing Linux has no word for: pictures and file protection.
rm -rf Sources && mkdir Sources
app=../ThePit
cp $app/Ledger/{Ledger,Entries,PropAccount,Days,DayState}.swift $app/CheckIn/{CheckIn,Habit,Store,Sentence}.swift $app/Shared/{Clock,TradingDay}.swift $app/Sync/{Journal,Server,Sync}.swift $app/Calls/{Live,CallLine,CallServer,Calls}.swift $app/Notices/{NoticeServer,NoticeBook}.swift $app/Floor/{FloorItems,FloorHome}.swift Sources/
sed -i -e '/^import UIKit/d' -e '/MARK: Charts/,/MARK: Days/{/private func chartFile/,/^    }/!d}' Sources/Ledger.swift
sed -i 's/\[\.atomic, \.completeFileProtectionUntilFirstUserAuthentication\]/.atomic/' Sources/*.swift
sed -i '1i #if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif' Sources/Server.swift
{ echo 'import Foundation'; sed -n '/^struct Secrets/,/^    @discardableResult/p' $app/Sync/Secrets.swift; echo '}'; echo 'extension Phrase { static func mine(_ text: String) -> Phrase { Phrase(text: text, answers: .setup) } }'
  echo 'extension URL { static var applicationSupportDirectory: URL { temporaryDirectory } }'
  echo 'extension Bundle { var appName: String { "ThePit" } }'; } > Sources/Shim.swift

# The newer schema also has rules for pictures and for how fast anyone can post.
newer=$(grep -q take_quota "${SCHEMA:-../../docs/supabase/schema.sql}" && echo yes || true)
docker run --rm --network host -e NEWER="$newer" -v "$PWD":/work -w /work swift:6.2-noble swift test "$@"
