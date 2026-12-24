#!/bin/sh
# Runs the real compose file beside a Traefik set up like the server's, and checks both from outside.
set -eu
cd "$(dirname "$0")"
GITHUB_APP_KEY=$(openssl genrsa -traditional 2048 2>/dev/null | tr '\n' ' ')
export GITHUB_APP_KEY REPORTS_REPO=o/r GITHUB_APP_ID=1 APPLE_APP_ID=ABCDE12345.com.willharrison.zenalarm
trap 'docker compose down; docker rm -f smoke-traefik' EXIT
docker compose up -d --no-build --pull never --wait
docker run -d --name smoke-traefik --network host -v /var/run/docker.sock:/var/run/docker.sock:ro traefik:v3.6 \
  --providers.docker=true --providers.docker.exposedbydefault=false --entrypoints.websecure.address=:443
sleep 5
ALLOW_TEST_CERTIFICATE=1 node check-live.mjs zenalarm.srv2067137.hstgr.cloud 127.0.0.1
docker compose exec -T service sh -c '! touch /app/x 2>/dev/null'
