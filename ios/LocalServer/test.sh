#!/bin/bash
# Starts the throwaway server, runs the sync tests against it, and takes it down again. Needs Docker and nothing else.
set -euo pipefail
cd "$(dirname "$0")"
trap 'docker compose --profile functions down -v >/dev/null 2>&1' EXIT
docker compose up -d --wait db >/dev/null 2>&1
sql() { docker compose exec -T -e PGPASSWORD=local -e PGOPTIONS="-c client_min_messages=warning" db psql -qX -v ON_ERROR_STOP=1 -h localhost "$@"; }
sql -U supabase_admin -d postgres -c "alter role authenticator password 'local'; alter role supabase_auth_admin password 'local'"
docker compose up -d >/dev/null 2>&1
for _ in $(seq 60); do curl -sf localhost:54321/auth/v1/health >/dev/null && break; sleep 1; done
sql -U postgres < ../../docs/supabase/schema.sql
# Twice, because it says it can be run again.
for _ in 1 2; do sql -U postgres < ../../docs/supabase/iphone-journal.sql; done

# Pit Boss's function comes from the website's folder. Without it, the tests that need it are skipped.
export FUNCTIONS=$(realpath -m "${FUNCTIONS:-../../supabase/functions}")
if [ -f "$FUNCTIONS/pit-boss/index.ts" ]; then
  part() { printf %s "$1" | basenc --base64url -w0 | tr -d =; }
  token() {
    local words; words="$(part '{"alg":"HS256","typ":"JWT"}').$(part "{\"role\":\"$1\",\"exp\":4102444800}")"
    printf '%s.%s' "$words" "$(printf %s "$words" | openssl dgst -sha256 -hmac local-only-secret-that-is-long-enough-32 -binary | basenc --base64url -w0 | tr -d =)"
  }
  export PIT_BOSS=1 ANON_KEY=$(token anon) SERVICE_KEY=$(token service_role)
  sql -U postgres < "$(dirname "$FUNCTIONS")/../docs/supabase/function-quotas.sql"
  docker compose --profile functions up -d >/dev/null 2>&1
  # Its first start fetches its packages.
  for i in $(seq 60); do
    [ "$(curl -s -o /dev/null -w '%{http_code}' -X POST localhost:54321/functions/v1/pit-boss)" = 401 ] && break
    [ "$i" = 60 ] && { docker compose --profile functions logs functions; exit 1; }
    sleep 1
  done
fi
until curl -sf localhost:54321/rest/v1/ >/dev/null; do sleep 1; done

# The app's files, minus the one thing Linux has no word for: pictures and file protection.
rm -rf Sources && mkdir Sources
app=../ThePit
cp $app/Ledger/{Ledger,Entries,PropAccount,Days,DayState}.swift $app/CheckIn/{CheckIn,Habit,Store,Sentence}.swift $app/Shared/{Clock,TradingDay}.swift $app/Sync/{Journal,Server,Sync}.swift $app/PitBoss/PitBoss.swift Sources/
sed -i -e '/^import UIKit/d' -e '/MARK: Charts/,/MARK: Days/{/private func chartFile/,/^    }/!d}' Sources/Ledger.swift
sed -i 's/\[\.atomic, \.completeFileProtectionUntilFirstUserAuthentication\]/.atomic/' Sources/*.swift
for file in Server PitBoss; do sed -i "1i #if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif" Sources/$file.swift; done
{ echo 'import Foundation'; sed -n '/^struct Secrets/,/^    @discardableResult/p' $app/Sync/Secrets.swift; echo '}'; echo 'extension Phrase { static func mine(_ text: String) -> Phrase { Phrase(text: text, answers: .setup) } }'
  echo 'extension URL { static var applicationSupportDirectory: URL { temporaryDirectory } }'; } > Sources/Shim.swift

docker run --rm --network host -e PIT_BOSS -v "$PWD":/work -w /work swift:6.2-noble swift test "$@"
