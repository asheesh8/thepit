#!/bin/bash
# Starts the throwaway server, runs the sync tests against it, and takes it down again. Needs Docker and nothing else.
# SCHEMA can name another copy of schema.sql to test against.
set -euo pipefail
cd "$(dirname "$0")"
# Keys for the throwaway server only.
half() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
token() {
  local body; body="$(printf '{"alg":"HS256","typ":"JWT"}' | half).$(printf '{"role":"%s","iss":"supabase","exp":4102444800}' "$1" | half)"
  echo "$body.$(printf %s "$body" | openssl dgst -sha256 -hmac local-only-secret-that-is-long-enough-32 -binary | half)"
}
export ANON; ANON=$(token anon); export SERVICE; SERVICE=$(token service_role)
# KEEP=1 leaves the server up, for looking around. Take it down with: docker compose --profile pit-boss down -v
[ -n "${KEEP:-}" ] || trap 'docker compose --profile pit-boss down -v >/dev/null 2>&1' EXIT
# The app's files, minus the one thing Linux has no word for: pictures and file protection.
rm -rf Sources && mkdir Sources
app=../ThePit
cp $app/Ledger/{Ledger,Entries,TradeDetails,PropAccount,Plan,Days,DayState}.swift $app/CheckIn/{CheckIn,Habit,CheckInStore,Sentence}.swift $app/Shared/{Clock,SavedFile,TradingDay}.swift $app/Sync/{AccountAccess,SignInProblem,SyncedItems,Server,Sync,Trader,Website}.swift $app/Calls/{Live,CallLine,CallServer,CallParts,Calls}.swift $app/Notices/{NoticeServer,NoticeBook}.swift $app/Playbook/{Strategy,Playbook,PlaybookRows,PlaybookSync,SharedStrategies}.swift $app/PitBoss/{PitBoss,Critique,PitBossServer}.swift $app/Floor/{FloorItems,FloorService}.swift Sources/
cp $app/CommunityNeeds/{FeatureRequest,CommunityNeedsService}.swift $app/Profile/{ProfileDetails,ProfileDetailsService}.swift $app/Badges/Badge.swift Sources/
sed -i -e '/^import UIKit/d' -e '/MARK: Charts/,/MARK: Days/{/private func chartFile/,/^    }/!d}' Sources/Ledger.swift
sed -i 's/\[\.atomic, \.completeFileProtectionUntilFirstUserAuthentication\]/.atomic/' Sources/*.swift
for file in Server PitBossServer; do sed -i "1i #if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif" Sources/$file.swift; done
{ echo 'import Foundation'; sed -n '/^struct Secrets/,/^    @discardableResult/p' $app/Sync/Secrets.swift; echo '}'; echo 'extension Phrase { static func mine(_ text: String) -> Phrase { Phrase(text: text, answers: .setup) } }'
  echo 'extension URL { static var applicationSupportDirectory: URL { temporaryDirectory } }'
  echo 'extension Bundle { var appName: String { "ThePit" } }'; } > Sources/Shim.swift
# A newer schema also has rules for pictures and for how fast anyone can post.
schema="${SCHEMA:-../../docs/supabase/schema.sql}"
newer=$(grep -q take_quota "$schema" && echo yes || true)
swift() { docker run --rm --network host -e PIT_BOSS -e NEWER="$newer" -v "$PWD":/work -w /work swift:6.2-noble swift "$@"; }
swift build --build-tests > build.log 2>&1 & building=$!

docker compose up -d --wait db >/dev/null 2>&1
sql() { docker compose exec -T -e PGPASSWORD=local -e PGOPTIONS="-c client_min_messages=warning" db psql -qX -v ON_ERROR_STOP=1 -h localhost "$@"; }
sql -U supabase_admin -d postgres -c "alter role authenticator password 'local'; alter role supabase_auth_admin password 'local'; alter role supabase_storage_admin password 'local'; create schema if not exists _realtime; alter schema _realtime owner to supabase_admin"
wait_for() { for _ in $(seq 90); do [[ $(curl -s -o /dev/null -w '%{http_code}' "$1") =~ ^($2)$ ]] && return; sleep 1; done; echo "Never started: $1"; docker compose logs --tail 20; exit 1; }
# One at a time where they prepare the same tables.
docker compose up -d gate mail auth >/dev/null 2>&1
wait_for localhost:54321/auth/v1/health 200
docker compose up -d >/dev/null 2>&1
wait_for localhost:54322/auth/v1/health 200
wait_for localhost:54321/storage/v1/status 200
# Realtime makes its own tables when it first starts, and the access rules are about those.
for _ in $(seq 90); do
  curl -s -m 5 localhost:54321/realtime/v1/api/tenants/realtime-dev/health >/dev/null || true
  [ "$(sql -U postgres -tAc "select to_regclass('realtime.messages') is not null")" = t ] && break
  sleep 1
done
sql -U postgres < "$schema"
[ -n "$newer" ] || sql -U postgres < ../../docs/supabase/function-quotas.sql
# Twice, because it says it can be run again.
for _ in 1 2; do
  cat ../../docs/supabase/{community-needs,iphone-journal,live-channel-access,floor,floor-extras,app-notifications}.sql | sql -U postgres
done
sql -U postgres < owner.sql
wait_for localhost:54321/rest/v1/ 200
wait_for localhost:54321/functions/v1/sign-in 405
wait_for localhost:54321/functions/v1/delete-account 405
# Pit Boss's function comes from the website's folder. Without it, the tests that need it are skipped.
export FUNCTIONS; FUNCTIONS=$(realpath -m "${FUNCTIONS:-../../supabase/functions}")
if [ -f "$FUNCTIONS/pit-boss/index.ts" ]; then
  export PIT_BOSS=1
  sql -U postgres < "$FUNCTIONS/../../docs/supabase/function-quotas.sql"
  docker compose --profile pit-boss up -d >/dev/null 2>&1
  wait_for localhost:54321/functions/v1/pit-boss "401|405"
fi
# A newer schema makes these itself, with rules of its own.
if [ -z "$newer" ]; then
for bucket in avatars charts; do
  curl -sf localhost:54321/storage/v1/bucket -H "Authorization: Bearer $SERVICE" -H 'Content-Type: application/json' -d "{\"id\":\"$bucket\",\"name\":\"$bucket\",\"public\":true}" >/dev/null
done
# What the README tells people to set up by hand.
sql -U supabase_admin -d postgres -c "create policy up on storage.objects for insert with check (auth.role() = 'authenticated'); create policy see on storage.objects for select using (true)"
fi

wait $building || { cat build.log; exit 1; }
swift test "$@"
