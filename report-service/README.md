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
