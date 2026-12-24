# Report service

Takes reports from ZenAlarm's **Report back** button and files each one as an issue
in a private GitHub repo. The design and threat model are in
[docs/report-back.md](../docs/report-back.md).

It is one Node process with no database. It needs four settings, described in
[.env.example](.env.example), and refuses to start without them.

## Work on it

`pnpm install`, then `pnpm run check` and `pnpm test`. The tests need the `openssl`
command. With Docker running, `docker build -t ghcr.io/will-harrison/zenalarm-reports:main .`
and `./smoke.sh` try the real container behind a Traefik like the server's.

## Deploy

1. A push to `main` publishes the image.
2. The first time, put the GitHub App's key in its file on the server, then create the
   project from `compose.yaml` with the four settings. The settings hold nothing secret.
   After that, update the project so it pulls the new image.
3. Run the **Report service** workflow by hand. It checks the live address, including that
   the connection uses the post-quantum key exchange.

To cut the service off, stop its project on the server, or delete the GitHub App's key.

## TestFlight's own feedback

`src/testflight.ts` files what testers send from TestFlight itself. It isn't part of the
service: a GitHub Actions job in the reports repo runs it every three hours.

1. In App Store Connect, make a Team API key with the **Developer** role, for this only.
2. In the reports repo, add the secrets `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8` (the
   whole text of the `.p8` file).
3. Copy `testflight-feedback.yml` to `.github/workflows/` there, and run it once by hand.

To stop it, disable the workflow in the reports repo, or revoke the key.
