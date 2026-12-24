#!/bin/sh
# Runs the real compose file beside a Traefik set up like the server's, and checks both from outside.
set -eu
cd "$(dirname "$0")"
GITHUB_APP_KEY_FILE=$(mktemp)
openssl genrsa -traditional -out "$GITHUB_APP_KEY_FILE" 2048 2>/dev/null
# User 1000 in the container has to read it. It's a throwaway key.
chmod 644 "$GITHUB_APP_KEY_FILE"
export GITHUB_APP_KEY_FILE REPORTS_REPO=o/r GITHUB_APP_ID=1 APPLE_APP_ID=ABCDE12345.com.willharrison.zenalarm
trap 'docker compose down; docker rm -f smoke-traefik; rm "$GITHUB_APP_KEY_FILE"' EXIT
docker compose up -d --no-build --pull never --wait
docker run -d --name smoke-traefik --network host -v /var/run/docker.sock:/var/run/docker.sock:ro traefik:v3.6 \
  --providers.docker=true --providers.docker.exposedbydefault=false --entrypoints.websecure.address=:443
sleep 5
ALLOW_TEST_CERTIFICATE=1 node check-live.mjs zenalarm.srv2067137.hstgr.cloud 127.0.0.1
docker compose exec -T service sh -c '! touch /app/x 2>/dev/null'
