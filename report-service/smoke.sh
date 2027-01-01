#!/bin/sh
# Runs the real compose file beside a Traefik set up like the server's, and checks both from outside.
set -eu
cd "$(dirname "$0")"
GITHUB_APP_KEY_FILE=$(mktemp)
openssl genrsa -traditional -out "$GITHUB_APP_KEY_FILE" 2048 2>/dev/null
# User 1000 in the container has to read it. It's a throwaway key.
chmod 644 "$GITHUB_APP_KEY_FILE"
export GITHUB_APP_KEY_FILE REPORTS_REPO=o/r GITHUB_APP_ID=1 APPLE_APP_ID=ABCDE12345.com.willharrison.zenalarm
trap '[ $? = 0 ] || docker logs --tail 40 smoke-traefik; docker compose down; docker rm -f smoke-traefik; rm "$GITHUB_APP_KEY_FILE"' EXIT
docker compose up -d --no-build --pull never --wait
docker run -d --name smoke-traefik --network host -v /var/run/docker.sock:/var/run/docker.sock:ro traefik:v3.6 \
  --providers.docker=true --providers.docker.exposedbydefault=false --entrypoints.websecure.address=:443
# Traefik needs a moment to open its port and find the service.
curl --silent --insecure --fail --noproxy '*' --retry 30 --retry-delay 1 --retry-all-errors --output /dev/null \
  --resolve zenalarm.srv2067137.hstgr.cloud:443:127.0.0.1 https://zenalarm.srv2067137.hstgr.cloud/health
ALLOW_TEST_CERTIFICATE=1 node check-live.mjs zenalarm.srv2067137.hstgr.cloud 127.0.0.1
docker compose exec -T service sh -c '! touch /app/x 2>/dev/null'
