#!/bin/bash
# SCHEMA can name another copy of schema.sql to test against.
# Starts the throwaway server, runs the sync tests against it, and takes it down again. Needs Docker and nothing else.
set -euo pipefail
cd "$(dirname "$0")"
trap 'docker compose down -v >/dev/null 2>&1' EXIT
docker compose up -d --wait db >/dev/null 2>&1
sql() { docker compose exec -T -e PGPASSWORD=local -e PGOPTIONS="-c client_min_messages=warning" db psql -qX -v ON_ERROR_STOP=1 -h localhost "$@"; }
sql -U supabase_admin -d postgres -c "alter role authenticator password 'local'; alter role supabase_auth_admin password 'local'"
docker compose up -d >/dev/null 2>&1
for _ in $(seq 60); do curl -sf localhost:54321/auth/v1/health >/dev/null && break; sleep 1; done
sql -U postgres < "${SCHEMA:-../../docs/supabase/schema.sql}"
# Twice, because it says it can be run again.
for _ in 1 2; do cat ../../docs/supabase/{iphone-journal,floor}.sql | sql -U postgres; done
sql -U postgres < owner.sql
until curl -sf localhost:54321/rest/v1/ >/dev/null; do sleep 1; done

# The app's files, minus the one thing Linux has no word for: pictures and file protection.
rm -rf Sources && mkdir Sources
app=../ThePit
cp $app/Ledger/{Ledger,Entries,PropAccount,Days,DayState}.swift $app/CheckIn/{CheckIn,Habit,Store,Sentence}.swift $app/Shared/{Clock,TradingDay}.swift $app/Sync/{Journal,Server,Sync}.swift $app/Floor/{FloorItems,FloorHome}.swift Sources/
sed -i -e '/^import UIKit/d' -e '/MARK: Charts/,/MARK: Days/{/private func chartFile/,/^    }/!d}' Sources/Ledger.swift
sed -i 's/\[\.atomic, \.completeFileProtectionUntilFirstUserAuthentication\]/.atomic/' Sources/*.swift
sed -i '1i #if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif' Sources/Server.swift
{ echo 'import Foundation'; sed -n '/^struct Secrets/,/^    @discardableResult/p' $app/Sync/Secrets.swift; echo '}'; echo 'extension Phrase { static func mine(_ text: String) -> Phrase { Phrase(text: text, answers: .setup) } }'
  echo 'extension URL { static var applicationSupportDirectory: URL { temporaryDirectory } }'; } > Sources/Shim.swift

docker run --rm --network host -v "$PWD":/work -w /work swift:6.2-noble swift test "$@"
