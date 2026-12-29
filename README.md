# veirahub-deploy

Runs [VeiraHub](https://github.com/Codeveira/veirahub) with Docker Compose:
the hub and its Postgres.

```sh
cp .env.example .env && chmod 600 .env   # fill it in
make doctor                       # checks .env, Docker and the image, changes nothing
make up-release                   # or `make up` to build from ../veirahub
make admin-create USERNAME=rescue # the emergency admin; prints its authenticator secret
```

If the emergency admin's password is forgotten or its phone lost,
`make admin-reset USERNAME=rescue` gives it a new password and a new
authenticator secret (printed once), unlocks it and logs it out everywhere.

The hub listens on `127.0.0.1:8500` and must be reached over HTTPS: put a
reverse proxy with TLS in front of it, at the address in
`VEIRAHUB_PUBLIC_URL`, and set `VEIRAHUB_TRUST_PROXY_HOPS=1` in `.env` so
the audit log and the login limit (20 failed logins per address in 10
minutes) see people's addresses, not the proxy's. To upgrade, set a newer `IMAGE_TAG`
in `.env` and run `make deploy-release`: it backs up first (`SKIP_BACKUP=1`
skips it), pulls the image and recreates the hub. Back up with `make backup`
(`BACKUP_KEEP` in `.env` keeps only the newest N dumps; empty keeps all), and keep
`VEIRAHUB_MASTER_KEY` with the backups: the hub (and `admin create`) won't
start with another key once its signing key exists; `make rotate-master-key`
moves to a new one (it stops the hub, re-encrypts every stored secret and
prints the new key to put in `.env`). `make restore
FILE=backup/veirahub-<timestamp>.sql` puts a dump back: it asks you to type
`restore`, dumps the current database first, stops the hub, replaces the
database and starts the hub again.

Installed before the database got an app role that isn't a superuser?
`./drop-db-superuser.sh` switches an existing one over: `veirahub` keeps
the database and everything in it but stops being the cluster superuser,
so a hole at the SQL level can't run programs in the postgres container.
Back up first and stop the hub (the script says how); running it twice is
harmless.

`monitoring/alerts.yml` has Prometheus alert rules (hub down, a tool that
stopped checking in, a failed or held directory sync, many failed logins, a
licence about to expire, an alerts webhook that stopped taking alerts), for a Prometheus scraping `/metrics` with
`VEIRAHUB_METRICS_TOKEN`; the scrape config is at its top. Or run the
bundled Prometheus and Grafana, with a ready-made dashboard: set
`VEIRAHUB_METRICS_TOKEN` and `GRAFANA_ADMIN_PASSWORD` in `.env`, then

```sh
docker compose -f docker-compose.yml -f docker-compose.monitoring.yml up -d
```

Grafana is at http://localhost:3001, Prometheus at http://localhost:9090
(both on 127.0.0.1 only).

Every audit log action, with when it's recorded and which are marked
serious, is in [AUDIT-ACTIONS.md](AUDIT-ACTIONS.md).
