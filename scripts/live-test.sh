#!/usr/bin/env bash
# Tests de bout en bout contre un vrai Uptime Kuma, jetable, dans Docker.
#
#   scripts/live-test.sh            # Uptime Kuma 2
#   scripts/live-test.sh 1          # Uptime Kuma 1.23
#   scripts/live-test.sh 2.5.13     # une version précise
#
# Le conteneur écoute sur 127.0.0.1 uniquement et il est supprimé à la fin.
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:-2}"
name="vigie-live-kuma-$$"
port="${VIGIE_LIVE_PORT:-3911}"

docker run -d --rm --name "$name" -p "127.0.0.1:$port:3001" \
    -e UPTIME_KUMA_DB_TYPE=sqlite "louislam/uptime-kuma:$version" >/dev/null
trap 'docker stop "$name" >/dev/null 2>&1 || true' EXIT

echo "▸ Démarrage d'Uptime Kuma $version sur le port $port…"
for _ in $(seq 1 90); do
    if curl -fsS -o /dev/null "http://127.0.0.1:$port/socket.io/?EIO=4&transport=polling"; then
        break
    fi
    sleep 2
done

echo "▸ Tests"
VIGIE_LIVE_URL="http://127.0.0.1:$port" swift test --filter VigieLiveTests
